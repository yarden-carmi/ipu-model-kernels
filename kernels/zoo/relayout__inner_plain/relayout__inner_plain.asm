{# Gather each channel at a pixel from the writer's rows. #}
{% macro group(count, tag) %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; DEC LR6 1 ;;
{% if count <= 32 %}
    LD.MULT R0 LR5 {{cr.in0}} ;;
{% for c in range(count) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; ADD LR5 LR5 {{cr.pitch}} {% if not loop.last %}; LD.MULT R0 LR5 {{cr.in0}}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR7 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{count - 1}} ;;
gather_{{tag}}:
    LD.MULT R0 LR5 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; INC LR7 1 ; ADD LR5 LR5 {{cr.pitch}} ; BLT.S LR7 LR14 gather_{{tag}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if count == 128 %}{{cr.full}}{% else %}{{cr.tail}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR11 LR1 ; SET LR9 CR0 ; SET LR3 CR0 ;;
width:
    SET LR4 LR11 ; SET LR8 CR0 ;;
height:
    SET LR5 LR4 ; SET LR6 CR0 {% if in0_d1 > 128 %}; SET LR12 CR0{% endif %} ;;
{% if in0_d1 > 128 %}
groups:
    {{group(128, 'full')}}
    SET LR6 CR0 ; INC LR12 1 ; BLT.S LR12 {{cr.groupslast}} groups ;;
{% endif %}
    {{group((in0_d1 - 1) % 128 + 1, 'tail')}}
    ADD LR4 LR4 {{cr.rowstep}} ; INC LR8 1 ; BLT.S LR8 {{cr.heightlast}} height ;;
    INC LR9 1 ; INC LR3 1 ; BLT.S LR9 {{cr.widthlast}} check_width ;;
    ADD LR1 LR1 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlast}} batch ;;
    HALT ;;
check_width:
    BLT.S LR3 LR15 width ;;
    SET LR3 CR0 ; INC LR11 1 ;;
    B width ;;
