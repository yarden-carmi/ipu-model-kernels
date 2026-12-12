{# Gather one spatial block for each channel, following the plain relayout. #}
{% set cache = in0_d1 > 1 and in0_d2 <= 128 %}
{% macro gather(n, tag, ds, cache_first=false) %}
{% if cache_first %}
    SET LR8 CR0 ; SET LR13 LR7 ;;
{% else %}
    SET LR8 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ; SET LR13 LR7 ;;
{% endif %}
    DEC LR8 1 ;;
{% if cache_first %}
    MULT.EE LR11 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.plane_step}} ;;
{% endif %}
{% if n > 32 %}
    SET LR14 CR0 ;; INC LR14 {{n - 3}} ;;
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.plane_step}} ; BLT.S LR8 LR14 gather_{{tag}} ;;
{% else %}
{% for c in range(n - (2 if cache_first else 1)) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.plane_step}} ;;
{% endfor %}
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR12 CR0 ;;
    DEC LR2 1 ; INC LR10 128 ;;
batch:
    SET LR1 LR12 ; SET LR3 CR0 ; SET LR6 CR0 ;;
{% if cache %}
    SET LR11 LR10 ; LD.MULT R1 LR1 {{cr.in0}} ;;
{% endif %}
pixel:
    SET LR7 LR1 {% if not cache or in0_d1 // 128 > 32 %}; SET LR9 CR0{% endif %} ;;
{% if in0_d1 // 128 %}
{% if cache %}
    {{gather(128, 'first', cr.full_ds, true)}}
    ADD LR7 LR13 {{cr.plane_step}} {% if in0_d1 // 128 > 32 %}; INC LR9 1{% endif %} ;;
{% if in0_d1 // 128 > 1 %}
{% if in0_d1 // 128 <= 32 %}
{% for b in range(1, in0_d1 // 128) %}
    {{gather(128, 'unroll' ~ b, cr.full_ds)}}
{% if not loop.last or in0_d1 % 128 %}
    ADD LR7 LR13 {{cr.plane_step}} ;;
{% endif %}
{% endfor %}
{% else %}
block:
    {{gather(128, 'full', cr.full_ds)}}
    ADD LR7 LR13 {{cr.plane_step}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.blocks}} block ;;
{% endif %}
{% endif %}
{% else %}
block:
    {{gather(128, 'full', cr.full_ds)}}
    ADD LR7 LR13 {{cr.plane_step}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.blocks}} block ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{gather(in0_d1 % 128, 'tail', cr.tail, cache and in0_d1 < 128)}}
{% endif %}
    INC LR3 1 ; INC LR6 1 {% if cache %}; INC LR11 1{% endif %} ;;
{% if in0_d2 > 128 %}
    BLT.S LR3 LR10 next_pixel ;;
    SET LR3 CR0 ; INC LR1 1 ;;
next_pixel:
{% endif %}
    BLT.S LR6 {{cr.pixels}} pixel ;;
    ADD LR12 LR12 LR15 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.batches}} batch ;;
    HALT ;;
