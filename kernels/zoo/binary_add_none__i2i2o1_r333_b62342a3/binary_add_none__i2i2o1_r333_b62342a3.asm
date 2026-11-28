// Gather each output row from the two differently oriented inputs.
{% macro advance(reg, n) %}
{% for i in range((n + 254) // 255) %}INC {{ reg }} {{ [255, n - 255*i] | min }} ;;{% endfor %}
{% endmacro %}
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
column:
{% for b in range((out0_d1 + 127) // 128) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 LR12 ;;
    SET LR6 CR0 ;;
    {{ advance('LR5', b * 128 * (out0_d2 // 128)) }}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    {% if [128, out0_d1 - b*128] | min > 1 %}
    INC LR6 {{ [128, out0_d1 - b*128] | min - 2 }} ;;
gather1_{{ b }}:
    MULT.EE LR11 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD0 7 ;;
    ADDBI LRD0 1 ; ADD LR5 LR5 {{ cr.stride }} ; DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BNE LR6 CR0 gather1_{{ b }} ;;
    {% endif %}
    MULT.EE LR11 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD0 7 ;;
    SET LR5 LR9 ;;
    {{ advance('LR5', b) }}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR4 LR5 ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.input_rows }} next_row_{{ b }} ;;
    SET LR4 LR5 ;;
next_row_{{ b }}:
    LD.MULT R1 LR4 {{ cr.in0 }} ;;
    MULT.VE LR10 CR1 0 LR15 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if b == (out0_d1-1)//128 else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ;;
{% endfor %}
    {{ advance('LR9', out0_d1 // 128) }}
    INC LR10 {{ out0_d1 % 128 }} ;;
    BLT.S LR10 LR7 in0_ok ;;
    DEC LR10 128 ; INC LR9 1 ;;
in0_ok:
    INC LR11 1 ;;
    BLT.S LR11 LR7 in1_ok ;;
    SET LR11 CR0 ; INC LR12 1 ;;
in1_ok:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d2 }} column ;;
    HALT ;;
