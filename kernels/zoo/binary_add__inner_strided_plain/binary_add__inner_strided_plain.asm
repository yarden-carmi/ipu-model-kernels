{% macro plane(a) %}
    {# in1 packs (d1, d0) into lanes and steps through d2 in memory. #}
    {% set in1_step = (in1_d1 + 128 // in1_d0 - 1) // (128 // in1_d0) %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    SET LR12 CR0 ; INC LR10 {{ a }} ;;
    INC LR12 {{ a }} ;;
row_{{ a }}:
    SET LR2 CR0 ; SET LR3 LR10 ; SET LR11 LR13 ;;
divide_{{ a }}:
    BLT.S LR3 {{ cr.in0_d2 }} divided_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; B divide_{{ a }} ;;
divided_{{ a }}:
    {# The load sees LR11 after the increment in the first MULT word. #}
    SET LR7 CR0 ; SET LR6 CR0 ; DEC LR11 {{ in1_step }} ;;
element_{{ a }}:
    SET LR4 LR2 ; SET LR5 LR3 ;;
lane_divide_{{ a }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR5 LR14 lane_ready_{{ a }} ;;
    SUB LR5 LR5 LR14 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% if in0_d2 > 256 %}; B lane_divide_{{ a }}{% endif %} ;;
lane_ready_{{ a }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR2 LR2 {{ cr.stride_rows }} ; ADD LR3 LR3 {{ cr.stride_rem }} ; INC LR11 {{ in1_step }} ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR7 1 ; BLT.S LR3 {{ cr.in0_d2 }} no_carry_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ;;
no_carry_{{ a }}:
    INC LR6 1 ; BEQ LR7 {{ cr.out0_d2 }} final_{{ a }} ;;
    BLT.S LR6 LR14 element_{{ a }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; SET LR6 CR0 ; B element_{{ a }} ;;
final_{{ a }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    INC LR10 {{ out0_d0 }} ; INC LR9 1 ; INC LR12 {{ in1_d0 }} ;;
    {% if in1_d1 > 128 // in1_d0 %}
    BLT.S LR12 LR15 packed_ready_{{ a }} ;;
    DEC LR12 {{ (128 // in1_d0) * in1_d0 }} ; INC LR13 1 ;;
packed_ready_{{ a }}:
    {% endif %}
    BLT.S LR9 {{ cr.out0_d1 }} row_{{ a }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR14 128 ;;
    INC LR15 {{ (128 // in1_d0) * in1_d0 }} ;;
{% for a in range(out0_d0) %}
    {{ plane(a) }}
{% endfor %}
    HALT ;;
