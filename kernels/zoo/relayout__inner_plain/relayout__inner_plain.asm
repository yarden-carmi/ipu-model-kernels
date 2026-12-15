{# Each output row gathers a group of sixteen rows for one pixel. #}
{% macro process(n, ds, label) %}
    SET LR4 LR8 ; SUB LR5 LR9 {{cr.groups}} ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
{{label}}_pixel:
    SET LR6 LR4 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% for s in range(n) %}
    SET LR2 LR6 ;;
    LD.MULT R0 LR2 {{cr.in0}} ;;
{% for a in range(in0_d0) %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; INC LR10 1 {% if not loop.last %}; ADD LR2 LR2 {{cr.plane}} ; LD.MULT R0 LR2 {{cr.in0}}{% endif %} ;;
{% endfor %}
    ADD LR6 LR6 {{cr.chunks}} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; ADD LR5 LR5 {{cr.groups}} ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 {{label}}_nowrap ;;
    INC LR4 1 ;;
{{label}}_nowrap:
    INC LR12 1 ; BLT.S LR12 {{cr.pixels}} {{label}}_pixel ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ;;
{% if in0_d1 // 16 %}
group:
    {{ process(16, cr.tail, 'full') }}
    ADD LR8 LR8 {{cr.groupstep}} ; INC LR9 1 ; INC LR13 1 ; BLT.S LR13 {{cr.fullgroups}} group ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{ process(in0_d1 % 16, cr.last, 'last') }}
{% endif %}
    HALT ;;
