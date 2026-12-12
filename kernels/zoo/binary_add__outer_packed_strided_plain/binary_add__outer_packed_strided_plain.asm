{# The view walks flat storage in x,y,b order. Translate its cursor into
   stored (b,y,x), then into the producer's lane-0 packed rows. #}
{% macro store(mask) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
{% macro add(mask, tag, count) %}
    SET LR5 CR0 ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
gather_{{ tag }}:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one_lane }}.L ; INC LR4 1 ; ADD LR2 LR2 {{ cr.xstep }} ;;
    BLT.S LR4 {{ cr.width }} advance_{{ tag }} ;;
    SET LR4 CR0 ; INC LR6 1 ;;
    BGE.S LR6 {{ cr.height }} batch_{{ tag }} ; ADD LR3 LR3 {{ cr.batches }} ;;
{% for i in range((in0_d0 + 127) // 128) %}
    BLT.S LR3 LR7 reset_row_{{ tag }} ;;
    SUB LR3 LR3 LR7 ; INC LR10 1 ;;
{% endfor %}
    B reset_row_{{ tag }} ;;
batch_{{ tag }}:
    SET LR6 CR0 ; INC LR13 1 ;;
    BLT.S LR13 LR7 batch_ready_{{ tag }} ;;
    SET LR13 CR0 ; INC LR12 1 ;;
batch_ready_{{ tag }}:
    SET LR10 LR12 ; SET LR3 LR13 ;;
reset_row_{{ tag }}:
    SET LR2 LR10 ;;
advance_{{ tag }}:
{% if tag == 'full' %}
    INC LR5 1 ;;
    BGE.S LR5 {{ count }} sum_{{ tag }} ;;
{% else %}
    INC LR5 1 ; BGE.S LR5 {{ count }} sum_{{ tag }} ;;
{% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; B gather_{{ tag }} ;;
sum_{{ tag }}:
    MULT.VE LR7 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; {{ store(mask) }} ;;
{% endmacro %}

    DEC LR1 1 ; INC LR7 128 ; DEC LR15 1 ;;
x_loop:
{% if out0_d0 * out0_d1 > 128 %}
    SET LR9 LR14 ;;
full_rows:
    {{ add('CR15.L', 'full', 'LR7') }}
    DEC LR9 1 ;;
    BNE LR9 CR0 full_rows ;;
{% endif %}
    {{ add(cr.tail ~ '.L', 'tail', 'LR15') }}
{% set padding = ((out0_d1 + 255) // 256) * 2 * out0_d0 - (out0_d0 * out0_d1 + 127) // 128 %}
{% if padding > 0 %}
    SET LR9 CR0 ;;
    INC LR9 {{ padding }} ;;
zero_rows:
    INC LR1 1 ; {{ store(cr.empty ~ '.L') }} ; DEC LR9 1 ;;
    BNE LR9 CR0 zero_rows ;;
{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 LR11 x_loop ;;
    HALT ;;
