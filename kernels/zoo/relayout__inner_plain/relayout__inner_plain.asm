{# The packed gather walks output pixels instead of channels. Within a pixel,
   successive lanes come from successive input planes at the same row/lane. #}
{% set cache_first = in0_d3 <= 128 and 1 < in0_d1 and in0_d1 < 128 %}
{% macro gather(n, tag, ds) %}
{% if cache_first %}
    SET LR8 CR0 ; SET LR13 LR7 ;;
{% else %}
    SET LR8 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ; SET LR13 LR7 ;;
{% endif %}
    DEC LR8 1 ;;
{% if n > 32 %}
    SET LR14 CR0 ;;
    INC LR14 {{n - 3}} ;;
{% endif %}
{% if cache_first %}
    MULT.EE LR11 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.plane_step}} ;;
{% endif %}
{% if n <= 32 %}
{% for c in range(n - (2 if cache_first else 1)) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.plane_step}} ;;
{% endfor %}
{% else %}
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.plane_step}} ; BLT.S LR8 LR14 gather_{{tag}} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}

{% macro group(tag, pixels) %}
    SET LR1 LR12 ; SET LR3 CR0 ; SET LR6 CR0 ;;
{% if cache_first %}
    {# Every pixel in this group shares the same first-channel source row. #}
    SET LR11 LR10 ; LD.MULT R1 LR1 {{cr.in0}} ;;
{% endif %}
pixel_{{tag}}:
{% if in0_d1 == 1 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% else %}
    SET LR7 LR1 ; SET LR9 CR0 ;;
{% if in0_d1 // 128 %}
{% if in0_d1 // 128 <= 32 %}
{% for b in range(in0_d1 // 128) %}
    {{gather(128, tag ~ '_full_' ~ b, cr.full_ds)}}
    ADD LR7 LR13 {{cr.plane_step}} ;;
{% endfor %}
{% else %}
block_{{tag}}:
    {{gather(128, tag ~ '_full', cr.full_ds)}}
    ADD LR7 LR13 {{cr.plane_step}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.blocks}} block_{{tag}} ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{gather(in0_d1 % 128, tag ~ '_tail', cr.tail)}}
{% endif %}
{% endif %}
    INC LR3 1 ; INC LR6 1 {% if cache_first %}; INC LR11 1{% endif %} ;;
{% if not cache_first %}
    BLT.S LR3 LR10 next_pixel_{{tag}} ;;
    SET LR3 CR0 ; INC LR1 1 ;;
next_pixel_{{tag}}:
{% endif %}
    BLT.S LR6 {{pixels}} pixel_{{tag}} ;;
    ADD LR12 LR12 LR15 ;;
{% endmacro %}

{% set pack = 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR12 CR0 ;;
    DEC LR2 1 ; INC LR10 128 ;;
batch:
{% if in0_d2 // pack %}
    SET LR5 CR0 ;;
full_group:
    {{group('full', cr.pixels)}}
    INC LR5 1 ;;
    BLT.S LR5 {{cr.groups}} full_group ;;
{% endif %}
{% if in0_d2 % pack %}
    {{group('tail', cr.tail_pixels)}}
{% endif %}
    ADD LR12 LR12 {{cr.batch_skip}} ; INC LR4 1 ;;
    BLT.S LR4 {{cr.batches}} batch ;;
    HALT ;;
