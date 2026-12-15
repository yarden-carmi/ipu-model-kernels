{# Gather each packed group of row positions for each input lane. #}
{% macro gather(label, count) %}
    SET LR6 LR4 ; SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR7 1 ;;
{% for b in range(in0_d0) %}
{% if b %}    SET LR6 LR4 ; {% for x in range(b) %}ADD LR6 LR6 {{cr.plane}} ;;{% endfor %} LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ;;{% endif %}
{% if count > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{count - 3}} ;;
{{label}}_g{{b}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ; BLT.S LR7 LR14 {{label}}_g{{b}} ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; ADD LR5 LR5 {{cr.groups}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
group:
    SET LR4 LR8 ; SUB LR5 LR9 {{cr.groups}} ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
pixel:
{% if in0_d1 >= 64 %}
    {{ gather('full', 64) }}
{% else %}
    {{ gather('short', in0_d1) }}
{% endif %}
    INC.MODP2 LR11 CR1 7 ; INC LR12 1 ;;
    BNE LR11 CR0 nowrap ;;
    INC LR4 1 ;;
nowrap:
    BLT.S LR12 {{cr.pixels}} pixel ;;
    ADD LR8 LR8 {{cr.groupstep}} ;;
    INC LR9 1 ; BLT.S LR9 {{cr.groupbound}} group ;;
    HALT ;;
