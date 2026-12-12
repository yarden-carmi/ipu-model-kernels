{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% set step = (in0_d2 + 127) // 128 %}
{% set pack = 2 - out0_d2 % 2 %}
{% set act = act_out0 | default('identity') %}
{# Keep the bias-seeded cyclic MAC, but vectorize over K and reduce
   directly into the lane of the packed output row. #}
{% macro mac(next=false, first=false) %}
{% if next %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR3 {{ds}} ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1
{%- else %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; INC LR1 {{step}} ; DEC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR3 {{ds}}
{%- endif %}
{%- endmacro %}
{% macro store(valid) %}
    ACTIVATE.QUANTIZE {{act}} {{valid}} {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ; SET LR3 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 {{cr.batches}} ;;
batch:
    SET LR6 CR0 ; SET LR13 {{cr.n}} ; SET LR3 CR0 ;;
{% if bias %}    DEC LR6 1 ;;{% endif %}
group:
{% for slot in range(pack) %}
    SET LR1 LR8 ; SET LR9 {{cr.samples}} ;;
sample_{{slot}}:
    SET LR2 LR1 ; SET LR4 LR6 ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{% if bias %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.one}}.L {{iq}} ; AGG.SUM.FIRST LR3 {{cr.one}}.L ;;
{% endif %}
{% if chunks <= 32 %}
{% for i in range(chunks) %}
    {{ mac(not loop.last, loop.first and not bias) }} ;;
{% endfor %}
{% else %}
    SET LR7 {{cr.chunks}} ;;
    DEC LR7 {{1 if bias else 2}} ;;
{% if not bias %}
    {{ mac(true, true) }} ;;
{% endif %}
chunk_{{slot}}:
    {{ mac(true) }} ; DEC LR7 1 ; BNE LR7 CR1 chunk_{{slot}} ;;
    {{ mac() }} ;;
{% endif %}
    INC LR3 1 ; BNE LR3 {{cr.last_lane}} continue_{{slot}} ;;
    {{store(ds)}}
continue_{{slot}}:
    BNE LR9 CR0 sample_{{slot}} ;;
    {{ 'SET LR6 LR4' if bias else 'ADD LR6 LR4 CR1' }} ; DEC LR13 1 ;;
{% endfor %}
{% if out0_d1 * pack % 128 %}
    {{store(cr.tail ~ '.L')}}
{% endif %}
    BNE LR13 CR0 group ;;
    SET LR8 LR1 ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    HALT ;;
