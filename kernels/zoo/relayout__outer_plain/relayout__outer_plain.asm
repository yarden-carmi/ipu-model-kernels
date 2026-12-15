{# Gather spatial positions from channel-lane input into plain spatial rows. #}
{% macro row(n, tag, ds) %}
    SET LR8 CR0 ;; DEC LR8 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if n > 1 and n < 128 %}
    SET LR11 CR0 ;; {% if n == 2 %}DEC LR11 1{% else %}INC LR11 {{n - 3}}{% endif %} ;;
{% endif %}
{% if n > 1 %}
pixel_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.pixel_step}} ; LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR8 {{cr.pixel_end if n == 128 else 'LR11'}} pixel_{{tag}} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.pixel_step}} ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
{% macro gather(n, tag, ds) %}
{% if n // 128 %}
    SET LR9 CR0 ;
    {% if n // 128 > 1 %}SET LR14 CR0{% endif %} ;;
    {% if n // 128 > 1 %}INC LR14 {{ n // 128 - 1 }} ;;{% endif %}
chunk_{{tag}}:
    {{row(128, tag ~ 'full', cr.full_ds)}}
    {% if n // 128 > 1 %}INC LR9 1 ; BLT.S LR9 LR14 chunk_{{tag}} ;;{% endif %}
{% endif %}
{% if n % 128 %}
    {{row(n % 128, tag ~ 'tail', ds)}}
{% endif %}
{% endmacro %}
{% macro channels(count, tag) %}
    SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;; {% if count > 1 %}INC LR15 {{count - 1}} ;;{% endif %}
channel_{{tag}}:
    SET LR7 LR10 ; SET LR6 CR0 ;;
{% set pack = 128 // in0_d3 %}
{% if in0_d2 // pack %}
pair_{{tag}}:
    {{gather(pack * in0_d3, tag ~ 'p', cr.pair_tail)}}
    INC LR6 1 {% if in0_d2 // pack > 1 %}; BLT.S LR6 {{cr.pairs_end}} pair_{{tag}}{% endif %} ;;
{% endif %}
{% if in0_d2 % pack %}
    {{gather((in0_d2 % pack) * in0_d3, tag ~ 'r', cr.odd_tail)}}
{% endif %}
    INC LR3 1 ; INC LR5 1 {% if count > 1 %}; BLT.S LR5 LR15 channel_{{tag}}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
batch:
    SET LR10 LR13 ; SET LR12 CR0 ;;
{% if in0_d1 // 128 %}
block:
    {{channels(128, 'full')}}
    INC LR10 1 ; INC LR12 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR12 {{cr.blocks_end}} block{% endif %} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{channels(in0_d1 % 128, 'last')}}
{% endif %}
    ADD LR13 LR13 {{cr.batch_step}} ; INC LR4 1 {% if in0_d0 > 1 %}; BLT.S LR4 {{cr.batch_end}} batch{% endif %} ;;
    HALT ;;
