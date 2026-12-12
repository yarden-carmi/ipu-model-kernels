{# Gather input rows into the output height lanes. #}
{% macro gather(n, tag, ds) %}
    SET LR8 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ; SET LR13 LR7 ;;
    DEC LR8 1 {% if n > 32 %}; SET LR14 CR0{% endif %} ;;
{% if n > 1 %}
{% if n <= 32 %}
{% for i in range(n - 1) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.row_step}} ;;
{% endfor %}
{% else %}
    INC LR14 {{n - 3}} ;;
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR13 {{cr.in0}} ; ADD LR13 LR13 {{cr.row_step}} ; BLT.S LR8 LR14 gather_{{tag}} ;;
{% endif %}
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;; DEC LR2 1 ; SET LR12 CR0 ; SET LR15 CR0 ;; INC LR15 128 ;;
batch:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR11 LR12 ;;
pixel:
    SET LR6 CR0 ; SET LR10 LR11 ;;
channel:
    SET LR7 LR10 ; SET LR9 CR0 ;;
{% if in0_d2 // 128 %}
block:
    {{gather(128, 'full', cr.full_ds)}}
    ADD LR7 LR13 {{cr.row_step}} ; INC LR9 1 ;; BLT.S LR9 {{cr.blocks}} block ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{gather(in0_d2 % 128, 'tail', cr.tail)}}
{% endif %}
    ADD LR10 LR10 {{cr.plane_step}} ; INC LR6 1 ;; BLT.S LR6 {{cr.channels}} channel ;;
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR3 LR15 next_pixel ;;
    SET LR3 CR0 ; INC LR11 1 ;;
next_pixel:
    BLT.S LR5 {{cr.width}} pixel ;;
    ADD LR12 LR12 {{cr.batch_step}} ; INC LR4 1 ;; BLT.S LR4 {{cr.batches}} batch ;;
    HALT ;;
