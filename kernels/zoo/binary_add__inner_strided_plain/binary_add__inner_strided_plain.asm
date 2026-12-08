{% macro add_row(mask, prefetch, branch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %} {{ branch }} ;;
{% endmacro %}
{% if true %}
{# The view interleaves the outer and middle dimensions and strides across
   the stored flat input. Gather directly into the accumulator. #}
outer:
    SET LR2 CR0 ; SET LR3 LR5 ; SET LR12 CR0 ;;
normalize:
    BLT.S LR3 {{ cr.width }} normalized ;;
    SUB LR3 LR3 {{ cr.width }} ; ADD LR2 LR2 LR15 ; B normalize ;;
normalized:
{% for chunk in range((out0_d2 + 127) // 128) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR6 CR0 ;;
gather_{{ chunk }}:
    SET LR12 LR2 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR4 LR3 ; BLE.S LR3 {{ cr.last_full_lane }} lane_{{ chunk }} ;;
    SUB LR4 LR4 {{ cr.last_full_lane }} ; INC LR12 1 ;;
    DEC LR4 1 ;;
lane_{{ chunk }}:
    ADDB LRD8 LR4 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADD LR3 LR3 {{ cr.step_rem }} ; ADD LR2 LR2 {{ cr.step_rows }} ; ADDBI LRD10 1 ;;
    BLT.S LR3 {{ cr.width }} nowrap_{{ chunk }} ;;
    SUB LR3 LR3 {{ cr.width }} ; ADD LR2 LR2 LR15 ;;
nowrap_{{ chunk }}:
    INC LR6 1 ; BLT.S LR6 {% if chunk == (out0_d2 + 127) // 128 - 1 %}{{ cr.last_tail_lane }}{% else %}{{ cr.last_full_lane }}{% endif %} gather_{{ chunk }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if chunk == (out0_d2 + 127) // 128 - 1 %}{{ cr.tail }}{% else %}CR15{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endfor %}
    INC LR7 1 ; INC LR13 1 ; INC LR5 {{ out0_d0 }} ;;
    BLT.S LR13 LR14 next_row ;;
    SET LR13 CR0 ; SET LR12 LR14 ;;
    DEC LR12 1 ;;
reset_start:
    DEC LR5 {{ out0_d0 }} ; INC LR13 1 ; BLT.S LR13 LR12 reset_start ;;
    INC LR5 1 ; SET LR13 CR0 ;;
next_row:
    BLT.S LR7 {{ cr.logical_rows }} outer ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row(cr.tail, true, '; BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add_row(cr.tail, false, '') }}
{% else %}
outer:
{% for chunk in range((out0_d2 + 127) // 128 - 1) %}
    {{ add_row('CR15', true, '') }}
{% endfor %}
    {{ add_row(cr.tail, true, '; INC LR3 1 ; BLT.S LR3 LR15 outer') }}
{% endif %}
{% endif %}
{% if pad_rows %}
    SET LR6 CR0 ; SET LR8 CR0 ;;
{% for i in range((pad_rows + 127) // 128) %}
    INC LR8 {{ [128, pad_rows - i * 128] | min }} ;;
{% endfor %}
clear_padding:
    SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 LR8 clear_padding ;;
{% endif %}
    HALT ;;
