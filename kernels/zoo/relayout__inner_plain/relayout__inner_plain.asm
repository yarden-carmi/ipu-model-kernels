{# Input row (batch * channels + channel) * chunks + chunk.
   Gather one token across channels, with the next channel loaded ahead. #}
{% macro gather(dest) %}
    MULT.EE LR7 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ dest }} {{ cr.one }}.L
{%- endmacro %}
{% macro store() %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ;;
chunk:
    SET LR7 {{ cr.minus_one }} ; SET LR9 {{ cr.minus_one }} ; SET LR8 LR3 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
token:
{% if in0_d1 > 1 %}
    {{ gather('LR9') }} ; INC LR7 1 ; INC LR9 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.stride }} ;;
{% if in0_d1 > 2 %}
channel:
    {{ gather('LR9') }} ; INC LR9 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.stride }} ; BLT.S LR9 {{ cr.channel_last }} channel ;;
{% endif %}
    {# The final channel stores this token while loading channel zero for the next. #}
    {{ gather(lr.final_channel) }} ; SET LR9 {{ cr.minus_one }} ; SET LR8 LR3 ; INC LR2 1 ; {{ store() }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR7 {{ cr.lane_last }} token ;;
{% else %}
    {{ gather('LR0') }} ; INC LR7 1 ; INC LR2 1 ; {{ store() }} ; BLT.S LR7 {{ cr.lane_last }} token ;;
{% endif %}
    INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.chunk_last }} chunk ;;
    ADD LR3 LR3 {{ lr.batch_skip }} ; INC LR5 1 ; BLT.S LR5 {{ cr.batch_last }} batch ;;
    HALT ;;
