{# Flat input storage is the NCHW view's physical order. Each tile covers
   three consecutive scanlines, with a cyclic window for row crossings. #}
{% macro pipelined(label, count, crossing) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR13 LR4 CR1 ;;
{% if count > 1 %}
    INC LR14 {{ count - 2 }} ;;
{{ label }}:
{% if crossing %}
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR15 ;;
{% endif %}
    MULT.RC.VE LR10 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR6 LR5 LR15 ;;
    MULT.RC.VE LR10 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.pitch }} ; ADD LR13 LR13 {{ cr.pitch }} ; INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR5 LR14 {{ label }} ;;
{% endif %}
{% if crossing %}
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR15 ;;
{% endif %}
    MULT.RC.VE LR10 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR6 LR5 LR15 ;;
    MULT.RC.VE LR10 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.pitch }} ;;
{% endmacro %}

{% macro reduce(label, count, repeat) %}
    SET LR5 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR2 {{ cr.coeff }} ;;
    INC LR2 1 ;;
    LD.MULT R1 LR2 {{ cr.coeff }} ;;
    INC LR2 1 ;;
{% if m % 128 == 0 %}
    ADD LR13 LR10 LR12 ;;
    BLT.S LR15 LR13 {{ label }}_cross ;;
    {{ pipelined(label, count, false) }}
    B {{ label }}_end ;;
{{ label }}_cross:
    {{ pipelined(label ~ '_wide', count, true) }}
{{ label }}_end:
{% else %}
    INC LR14 {{ count }} ;;
{{ label }}:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR13 LR10 LR12 ; ADD LR6 LR4 CR1 ;;
    BGE.S LR15 LR13 {{ label }}_mac ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR15 ;;
{{ label }}_mac:
    MULT.RC.VE LR10 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR6 LR5 LR15 ;;
    MULT.RC.VE LR10 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR5 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
    INC LR10 64 ;;
    BLT.S LR10 LR15 {{ label }}_advance ;;
    SUB LR10 LR10 LR15 ; INC LR4 1 ;;
{{ label }}_advance:
    BLT.S LR5 LR14 {{ label }} ;;
{% endif %}
{% if repeat %}
    DEC LR7 1 ;;
    BNE LR7 CR0 chunks ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 {{ cr.tiles }} ;;
copy:
    LD.MULT R0 LR10 {{ cr.in1 }} ; DEC LR1 1 ;;
    BEQ LR1 CR0 copy_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B copy ;;
copy_tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; SET LR1 {{ cr.tiles }} ;;
    BLT.S LR10 {{ cr.copy_rows }} copy ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    SET LR1 CR0 ;;
tile:
    SET LR2 CR0 ; SET LR9 {{ cr.n }} ; ADD LR8 LR1 {{ cr.copy_rows }} ;;
    ADD LR13 LR1 CR1 ; SET LR12 CR0 ;;
    BEQ LR13 {{ cr.tiles }} tail_tile ;;
    INC LR12 {{ 3 * out0_d3 }} ; B channel ;;
tail_tile:
    INC LR12 {{ ((out0_d2 - 1) % 3 + 1) * out0_d3 }} ;;
channel:
    LD.MULT R0 LR2 {{ cr.coeff }} ; SET LR4 LR11 ; SET LR10 LR3 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ; INC LR2 1 ;;
    LD.MULT R1 LR2 {{ cr.coeff }} ;;
    MULT.EE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ;;
{% if k > 128 %}
    INC LR7 {{ (k - 1) // 128 }} ;;
chunks:
    {{ reduce('body', 128, true) }}
{% endif %}
    {{ reduce('last', (k - 1) % 128 + 1, false) }}
    ADD LR13 LR1 CR1 ;;
    BEQ LR13 {{ cr.tiles }} store_tail ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B stored ;;
store_tail:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
stored:
    ADD LR8 LR8 {{ cr.tiles }} ; DEC LR9 1 ;;
    BNE LR9 CR0 channel ;;
    INC LR1 1 ; INC LR3 {{ 3 * out0_d3 }} ;;
    BEQ LR1 {{ cr.tiles }} exit ;;
    BLT.S LR3 LR15 tile ;;
    SUB LR3 LR3 LR15 ; INC LR11 1 ; B tile ;;
exit:
    HALT ;;
