{% macro add(mask, prefetch=false, looping=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if looping %} ; INC LR6 1 ; BLT.S LR6 LR15 row{% endif %} ;;
{% endmacro %}
{% if out0_d1 > 1 and out0_d2 % 128 == 0 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR3 CR0 ;;
transpose_group:
    SET LR4 LR3 ; SET LR5 LR2 ; SET LR9 CR0 ;;
transpose_chunk:
    SET LR6 CR0 ; SET LR10 {{ cr.lane_count }} ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
transpose_element:
    MULT.EE LR5 CR1 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.scalar }}.L ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.scalar }}.L ; ADD LR4 LR4 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lanes }} ;;
    BLT.S LR5 {{ cr.lane_count }} no_carry ;;
    SUB LR5 LR5 {{ cr.lane_count }} ; INC LR4 1 ;;
no_carry:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR10 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.last_lane }} transpose_element ;;
    SET LR11 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 LR13 transpose_chunk ;;
    INC LR2 1 ; INC LR7 1 ; BLT.S LR2 {{ cr.last_lane }} no_group_carry ;;
    SET LR2 CR0 ; INC LR3 1 ;;
no_group_carry:
    BLT.S LR7 {{ cr.last_group }} transpose_group ;;
    HALT ;;
{% elif out0_d2 <= 128 %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 > 1 %}
single_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR14 single_loop ;;
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    HALT ;;
{% elif out0_d2 % 128 == 0 %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
flat_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR14 flat_loop ;;
{% endif %}
    {{ add('CR15.L') }}
    HALT ;;
{% else %}
    SET LR1 CR0 ;;
batch:
    SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if 1 < (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128 - 1) %}
    {{ add('CR15.L', true) }}
{% endfor %}
{% elif out0_d2 > 128 %}
row:
    {{ add('CR15.L', true, true) }}
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    DEC LR12 1 ; BGT.S LR12 CR1 batch ;;
    HALT ;;
{% endif %}
