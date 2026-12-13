{% macro add(mask, prefetch=false, looping=false, flat=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if looping %}; INC LR6 1 ; BLT.S LR6 LR15 row{% endif %}{% if flat %}; BLT.S LR1 LR14 flat_loop{% endif %} ;;
{% endmacro %}
{% if out0_d1 > 1 and out0_d2 % 128 == 0 %}
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
view_row:
    SET LR7 LR5 ; SET LR8 CR0 ;;
view_chunk:
    SET LR2 LR7 ; SET LR3 LR6 ; SET LR4 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_lane }}.L ;;
view_next:
    ADD LR2 LR2 {{ cr.view_step_rows }} ; ADD LR3 LR3 {{ cr.view_step_lanes }} ; INC LR4 1 ; BLT.S LR3 LR13 view_no_carry ;;
    SUB LR3 LR3 {{ cr.view_width }} ; INC LR2 1 ;;
view_no_carry:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_lane }}.L ; BLT.S LR4 LR11 view_next ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR15 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR1 1 ;;
    ADD LR7 LR7 {{ cr.view_rows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.view_chunks }} view_chunk ;;
    INC LR6 1 ; INC LR9 1 ;;
    BLT.S LR6 {{ cr.view_width }} view_row_done ;;
    SET LR6 CR0 ; INC LR5 1 ;;
view_row_done:
    BLT.S LR9 {{ cr.view_rows }} view_row ;;
{% if (out0_d1 % 16) != 0 %}
pad_rows:
    SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; DEC LR10 1 ; BGT.S LR10 CR1 pad_rows ;;
{% endif %}
    HALT ;;
{% elif out0_d2 % 128 == 0 %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
flat_loop:
    {{ add('CR15.L', true, false, true) }}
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
