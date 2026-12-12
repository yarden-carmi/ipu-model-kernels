{% macro chunk(count, name) %}
    SET LR13 LR3 ;;
{% for pair in range(2) %}
    SET LR3 LR13 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.plane }} ;;
{% if count > 1 %}
    DEC LR6 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 127 ; INC LR12 {{ count - 2 }} ;;
lane_{{ name }}_{{ pair }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.plane }} ; BLT.S LR6 LR12 lane_{{ name }}_{{ pair }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR6 128 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ; DEC LR5 1 ;;
channel:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
row:
    ADD LR4 LR15 {{ cr.bias_offset }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR4 LR15 ; SET LR3 LR2 ;;
    DEC LR4 1 ; SUB LR3 LR3 {{ cr.plane }} ;;
{% if k // 128 > 0 %}
    SET LR14 CR0 ;;
{% if k // 128 > 1 %}
    INC LR14 {{ k // 128 - 1 }} ;;
{% endif %}
full_chunk:
    {{ chunk(128, 'full') }}
    DEC LR14 1 ; BNE LR14 CR0 full_chunk ;;
{% endif %}
{% if k % 128 %}
    {{ chunk(k % 128, 'remainder') }}
{% endif %}
    BEQ LR9 {{ cr.last_x }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR9 1 ; B next ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.spatial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR9 CR0 ;;
next:
    INC LR2 1 ; BLT.S LR2 {{ cr.last_row }} row ;;
    ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} channel ;;
    HALT ;;
