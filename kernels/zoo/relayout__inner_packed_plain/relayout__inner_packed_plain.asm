{# Gather each channel at the current spatial location into its output lane. #}
{% macro chunk(label, limit, ds, advance) %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{label}}:
    LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ;;
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; BLT.S LR5 {{limit}} {{label}} ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 {% if advance %}; INC.MODP2 LR4 CR1 7{% endif %} ;;
{% endmacro %}

{% macro pixels(tag) %}
    SET LR10 CR0 ;;
pixel_{{tag}}:
    SUB LR6 LR1 {{cr.plane}} ;;
{% if in0_d1 // 128 > 0 %}
    SET LR9 CR0 ;;
full_{{tag}}:
    {{ chunk('chan_full_' ~ tag, 'LR8', cr.full, false) }}
    INC LR9 1 ; BLT.S LR9 {{cr.full_limit}} full_{{tag}} ;;
{% endif %}
{% if in0_d1 % 128 > 0 %}
    {{ chunk('chan_tail_' ~ tag, cr.tail_loop, cr.tail_ds, true) }}
{% else %}
    INC.MODP2 LR4 CR1 7 ;;
{% endif %}
    BNE LR4 CR0 no_carry_{{tag}} ;;
    INC LR1 1 ;;
no_carry_{{tag}}:
    INC LR10 1 ; BLT.S LR10 {{cr.width_limit}} pixel_{{tag}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; SET LR12 CR0 ;;
    INC LR8 126 ;;
batch:
    SET LR12 CR0 ;;
{% if in0_d2 // 9 > 0 %}
group:
    SET LR11 CR0 ; SET LR7 LR1 ; SET LR14 CR0 ;;
    INC LR14 8 ;;
height:
    {{ pixels('full') }}
    INC LR11 1 ; BLT.S LR11 LR14 height ;;
    ADD LR1 LR7 {{cr.group_rows}} ; SET LR4 CR0 ; INC LR12 1 ; BLT.S LR12 {{lr.group_limit}} group ;;
{% endif %}
{% if in0_d2 % 9 > 0 %}
    SET LR11 CR0 ; SET LR7 LR1 ; SET LR14 CR0 ;;
    INC LR14 {{in0_d2 % 9 - 1}} ;;
height_tail:
    {{ pixels('tail') }}
    INC LR11 1 ; BLT.S LR11 LR14 height_tail ;;
    ADD LR1 LR7 {{cr.group_rows}} ; SET LR4 CR0 ;;
{% endif %}
    ADD LR1 LR1 {{cr.next_batch}} ; INC LR3 1 ; BLT.S LR3 {{cr.batch_limit}} batch ;;
    HALT ;;
