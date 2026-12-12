{% if in0_d0 in [1, 2, 4, 8, 16, 32] and in0_d1 <= 256 and in0_d0 * in0_d1 <= 4096 %}
{# The packed row begins with interleaved batch elements, then padding. #}
{% macro pixels(count, tag) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR3 CR0 ;;
{% if count > 1 %}
    INC LR5 {{count - 1}} ;;
{% endif %}
pixel_{{tag}}:
    SET LR6 LR11 ;;
{% for group in range((in0_d1 + 63) // 64) %}
{% set group_n = [64, in0_d1 - 64 * group] | min %}
{% for row in range((in0_d0 * group_n + 127) // 128) %}
{% set n = [128, in0_d0 * group_n - 128 * row] | min %}
{% set unroll = 4 if (n // in0_d0) % 4 == 0 else 1 %}
    SET LR7 LR6 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    DEC LR8 1 ;;
    SET LR15 CR0 ;;
{% if n // in0_d0 // unroll > 1 %}
    INC LR15 {{n // in0_d0 // unroll - 1}} ;;
{% endif %}
    LD.MULT R0 LR7 {{cr.in0}} ;;
gather_{{tag}}_{{group}}_{{row}}:
{% for u in range(unroll) %}
{% for b in range(in0_d0) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 {% if loop.last %}; SUB LR7 LR7 {{cr.block_step}} {% if u == unroll - 1 %}; INC LR14 1{% endif %}{% else %}; ADD LR7 LR7 {{cr.batch_step}}{% endif %} ; LD.MULT R0 LR7 {{cr.in0}} {% if loop.last and u == unroll - 1 and n // in0_d0 // unroll > 1 %}; BLT.S LR14 LR15 gather_{{tag}}_{{group}}_{{row}}{% endif %} ;;
{% endfor %}
{% endfor %}
    SET LR6 LR7 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds if n == 128 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% for r in range((64 * in0_d0 + 127) // 128 - ((in0_d0 * group_n + 127) // 128)) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.out_step}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endfor %}
    INC LR3 1 ; INC LR4 1 {% if count > 1 %}; BLT.S LR4 LR5 pixel_{{tag}}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR2 1 ;;
{% if in0_d2 // 128 %}
chunk:
    {{pixels(128, 'full')}}
    INC LR11 1 ; INC LR12 1 {% if in0_d2 // 128 > 1 %}; BLT.S LR12 {{cr.batch_end}} chunk{% endif %} ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{pixels(in0_d2 % 128, 'tail')}}
{% endif %}
    HALT ;;
{% else %}
{# Gather each transposed output row directly from the input rows. #}
{% macro gather(n, tag, ds) %}
    SET LR7 LR10 ; SET LR8 CR0 ;;
    ADD LR7 LR7 LR11 ;;
    DEC LR8 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if n > 1 and n <= 32 %}
{% for i in range(n - 1) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.step}} ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% endfor %}
{% elif n > 32 %}
    SET LR14 CR0 ;;
    {% if n == 2 %}DEC LR14 1{% else %}INC LR14 {{n - 3}}{% endif %} ;;
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.step}} ; LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR8 LR14 gather_{{tag}} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR2 LR2 {{cr.out_step}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
{% macro block(n, tag, ds) %}
    SET LR11 CR0 ; SET LR2 LR9 ; SET LR13 CR0 ;;
    ADD LR2 LR2 LR6 ;;
    SUB LR2 LR2 {{cr.out_step}} ;;
{% if in0_d2 // 128 > 1 %}
{% for i in range((in0_d2 // 128 - 1) // 127) %}
    INC LR13 127 ;;
{% endfor %}
{% if (in0_d2 // 128 - 1) % 127 %}
    INC LR13 {{(in0_d2 // 128 - 1) % 127}} ;;
{% endif %}
{% endif %}
chunk_{{tag}}:
    SET LR3 CR0 ; SET LR4 CR0 ;;
{% if in0_d2 // 128 %}
pixel_{{tag}}:
    {{gather(n, tag ~ 'full', ds)}}
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR5 pixel_{{tag}} ;;
    INC LR11 1 {% if in0_d2 // 128 > 1 %}; BLT.S LR11 LR13 chunk_{{tag}}{% endif %} ;;
{% endif %}
{% if in0_d2 % 128 %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{in0_d2 % 128 - 1}} ;;
pixel_tail_{{tag}}:
    {{gather(n, tag ~ 'tail', ds)}}
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR13 pixel_tail_{{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR15 CR0 ; SET LR5 CR0 ;;
    INC LR5 127 ;;
batch:
    SET LR10 LR12 ; SET LR6 CR0 ;;
{% if in0_d1 // 128 %}
blocks:
    {{block(128, 'full', cr.full_ds)}}
    ADD LR10 LR10 {{cr.block_step}} ; INC LR6 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR6 {{cr.blocks_end}} blocks{% endif %} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{block(in0_d1 % 128, 'tail', cr.tail)}}
{% endif %}
    ADD LR12 LR12 {{cr.batch_step}} ; ADD LR9 LR9 {{cr.out_batch}} ; INC LR15 1 {% if in0_d0 > 1 %}; BLT.S LR15 {{cr.batch_end}} batch{% endif %} ;;
    HALT ;;
{% endif %}
