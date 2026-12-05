{# Each spatial input row contributes one product to the current packed channel row. #}
{% set blocks = (in0_d1 + 127) // 128 %}
{% set pack = [out0_d2, 128 // out0_d3] | min %}
{% set plane = (out0_d2 + pack - 1) // pack %}
{% macro product() %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.all_lanes }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD2 7
{% endmacro %}
{% macro packed_row(label, ds, last, count, next) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if count > 1 %}
    {{ product() }} ; INC LR1 {{ blocks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if count > 2 %}
{{ label }}:
    {{ product() }} ; ADDBI LRD2 1 ; INC LR1 {{ blocks }} ; INC LR6 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ last }} {{ label }} ;;
{% endif %}
{% endif %}
    {{ product() }} ; {% if count > 1 %}ADDBI LRD2 1 ;{% endif %} INC LR8 1 ; {% if next %}INC LR1 {{ blocks }} ;{% endif %} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR8 1 ; SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR13 LR9 ;;
{% for b in range(blocks) %}
{% set channels = [128, in0_d1 - 128 * b] | min %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ channels }} ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
channel_{{ b }}:
    SET LR1 LR13 ;;
{% if plane > 1 %}
    SET LR12 {{ cr.full_rows }} ;;
plane_{{ b }}:
    {{ packed_row('pixels_' ~ b, cr.full, cr.last, pack * out0_d3, true) }}
    DEC LR12 1 ; BNE LR12 CR1 plane_{{ b }} ;;
{% endif %}
    {{ packed_row('tail_' ~ b, cr.tail, cr.tail_last, ((out0_d2 - 1) % pack + 1) * out0_d3, false) }}
    ADDBI LRD4 1 ; DEC LR7 1 ; BNE LR7 CR1 channel_{{ b }} ;;
    INC LR11 1 ; INC LR13 1 ;;
{% endfor %}
    ADD LR9 LR9 {{ cr.batch_rows }} ; INC LR10 1 ; BLT.S LR10 {{ cr.batches }} batch ;;
    HALT ;;
