{# A channel owns one accumulator row. Sweep at most four resident K
   chunks at a time; each product reduces directly into its M lane. #}
{% set chunks = in0_d1 // 2 if in0_d3 == 64 and in0_d1 % 2 == 0 and in0_d2 % 2 == 0 else in0_d1 %}
{% macro dot(slot, pipeline='') %}
    MULT.RC.VV LR{{8+slot}} R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L {{pipeline}} ;;
{% endmacro %}
{% macro sweep(first, count) %}
{% for i in range(count) %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR{{8+i}} ; INC LR4 1 ;;
{% endfor %}
    SET LR3 CR0 ; SET LR12 CR0 ; SET LR7 LR13 ;;
    DEC LR3 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
    SET LR12 {{cr.stride}} ;;
{% if count > 1 %}
    DEC LR12 {{count-1}} ;;
{% endif %}
{% if in0_d2 > 1 %}
pos_{{first}}:
{% for i in range(count) %}
    {% set step = (' ; ADD LR7 LR7 LR12 ; BLT.S LR3 ' ~ cr.penultimate ~ ' pos_' ~ first) if loop.last else ' ; INC LR7 1' %}
    {{dot(i, '; LD.MULT R0 LR7 ' ~ cr.in0 ~ step ~ (' ; INC LR3 1' if loop.first else ''))}}
{% endfor %}
{% endif %}
{% for i in range(count) %}
    {{dot(i, ('' if loop.last else '; LD.MULT R0 LR7 ' ~ cr.in0 ~ ' ; INC LR7 1') ~ (' ; INC LR3 1' if loop.first else ''))}}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for i in range(1,4) %}
    SET LR{{8+i}} CR0 ;;
{% for j in range(i) %}
    INC LR{{8+i}} 128 ;;
{% endfor %}
{% endfor %}
    SET LR8 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; DEC LR2 1 ;;
channel:
    LD.MULT R0 LR5 {{cr.in1}} ; SET LR13 LR1 ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
{% for first in range(0,chunks,4) %}
{% if first %}
    INC LR13 4 ;;
{% endif %}
    {{sweep(first, [4, chunks-first] | min)}}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR2 1 ;;
    BLT.S LR2 {{cr.last_channel}} channel ;;
    ADD LR1 LR1 {{cr.batch_stride}} ; BLT.S LR5 LR15 batch ;;
    HALT ;;
