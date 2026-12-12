{% set chunks = (k + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro product(first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR7 {{ full }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR8 1 ; SET LR1 {{ cr.width }} ;;
batch:
    SET LR15 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ; DEC LR15 1 ;;
channel:
{% if bias %}
    LD.MULT R1 LR15 {{ cr.w }} ; INC LR15 1 ;;
{% else %}
    INC LR15 1 ;;
{% endif %}
    SET LR13 LR12 ; SET LR10 CR0 ;;
pixel:
    INC LR7 1 ;;
    LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR5 LR13 ; SET LR14 LR15 ; SET LR4 CR0 ;;
{% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ full }} ;;
{% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product(not bias) }} ; LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
{% if 1 < chunks <= 32 %}
    {{ product() }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for chunk in range(1, chunks) %}
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product() }} ; LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product() }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
    {{ product() }} ; INC LR4 1 ;;
{% if chunks > 1 %}
chunk:
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product() }} ; LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product() }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.chunks }} chunk ;;
{% endif %}
{% endif %}
    ADD LR13 LR13 {{ cr.chunks }} ; INC LR10 1 ;;
    BLT.S LR7 {{ cr.last_lane }} no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
no_store:
    BLT.S LR10 {{ cr.pixels }} pixel ;;
    SET LR15 LR14 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
{% if (out0_d1 * out0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endif %}
    ADD LR12 LR12 {{ cr.batchstep }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
