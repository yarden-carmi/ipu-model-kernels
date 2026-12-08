{% set pack = 128 // out0_d3 %}
{% set chunks = (out0_d3 + 7) // 8 %}
{% macro row() %}
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% for i in range(chunks) %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 {{ 8 - out0_d3 if out0_d3 < 8 else 0 }} ;;
{% if i + 1 < chunks %}
    ADDBI LRD0 {{ 8 if i + 2 < chunks else out0_d3 - 8 * i - 8 }} ; ADDBI LRD2 {{ 8 if i + 2 < chunks else out0_d3 - 8 * i - 8 }} ;;
{% endif %}
{% endfor %}
{% if out0_d3 > 8 %}
    ADDBI LRD2 {{ -(out0_d3 - 8) }} ;;
{% endif %}
    ADDBI LRD2 {{ out0_d3 }} ; ADD LR5 LR5 {{ cr.channels }} ; INC LR8 1 ;;
{% endmacro %}
{% macro group(n, label, mask) %}
    SET LR2 {{ cr.src_lo }} ; SET LR3 {{ cr.src_hi }} ; SET LR8 CR0 ;;
{{ label }}:
    {{ row() }}
    BLT.S LR8 {{ n }} {{ label }} ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
batch:
    SET LR12 CR0 ;;
channel:
    SET LR5 LR10 ; SET LR7 CR0 ;;
{% if out0_d2 // pack > 0 %}
group_loop:
    {{ group('LR13', 'full_row', cr.full) }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.groups }} group_loop ;;
{% endif %}
{% if out0_d2 % pack %}
    {{ group('LR14', 'tail_row', cr.tail) }}
{% endif %}
    INC LR10 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.channels }} channel ;;
    ADD LR10 LR10 {{ cr.batch_skip }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
