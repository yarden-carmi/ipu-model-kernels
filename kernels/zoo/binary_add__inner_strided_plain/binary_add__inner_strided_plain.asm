{% macro plane(a) %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ a }} ;;
row_{{ a }}:
    SET LR2 CR0 ; SET LR3 LR10 ; SET LR6 CR0 ;;
divide_{{ a }}:
    BLT.S LR3 {{ cr.in0_d2 }} divided_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; B divide_{{ a }} ;;
divided_{{ a }}:
    SET LR7 CR0 ;;
element_{{ a }}:
    SET LR4 LR2 ; SET LR5 LR3 ;;
lane_divide_{{ a }}:
    BLT.S LR5 LR14 lane_ready_{{ a }} ;;
    SUB LR5 LR5 LR14 ; INC LR4 1 {% if in0_d2 > 256 %}; B lane_divide_{{ a }}{% endif %} ;;
lane_ready_{{ a }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ;;
    ADD LR2 LR2 {{ cr.stride_rows }} ; ADD LR3 LR3 {{ cr.stride_rem }} ; INC LR6 1 ;;
    BLT.S LR3 {{ cr.in0_d2 }} no_carry_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ;;
no_carry_{{ a }}:
    INC LR7 1 ;;
    BEQ LR7 {{ cr.out0_d2 }} final_{{ a }} ;;
    BLT.S LR6 LR14 element_{{ a }} ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; SET LR6 CR0 ; B element_{{ a }} ;;
final_{{ a }}:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    INC LR10 {{ out0_d0 }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.out0_d1 }} row_{{ a }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
{% for a in range(out0_d0) %}
    {{ plane(a) }}
{% endfor %}
    HALT ;;
