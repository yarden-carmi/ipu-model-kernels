{% macro gather(label, count, ds) %}
    SUB LR6 LR5 {{cr.step}} ; SET LR7 CR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ;;
{% if count > 1 %}
{{label}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ; INC LR7 1 ; BLT.S LR7 LR14 {{label}} ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro pixels(label, bound) %}
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR4 LR3 ;;
{{label}}_pixel:
    SET LR5 LR4 ;;
{% if in0_d1 // 128 %}
    SET LR9 CR0 ; SET LR14 CR0 ;;
    INC LR14 125 ;;
{{label}}_chunks:
    {{ gather(label ~ '_full', 128, cr.full) }}
    ADD LR5 LR6 {{cr.step}} ; INC LR9 1 ;;
{% if in0_d1 // 128 > 1 %}
    SET LR15 CR0 ;;
{% for i in range(0, in0_d1 // 128, 255) %} INC LR15 {{ [255, in0_d1 // 128 - i] | min }} ;;{% endfor %}
    BLT.S LR9 LR15 {{label}}_chunks ;
    ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    SET LR14 CR0 ;;
{% if in0_d1 % 128 == 2 %} DEC LR14 1 ;;
{% elif in0_d1 % 128 > 2 %} INC LR14 {{in0_d1 % 128 - 3}} ;;{% endif %}
    {{ gather(label ~ '_tail', in0_d1 % 128, cr.tail) }}
{% endif %}
    INC.MODP2 LR11 CR1 7 ; INC LR8 1 ;;
    BNE LR11 CR0 {{label}}_no_carry ;;
    INC LR4 1 ;;
{{label}}_no_carry:
    BLT.S LR8 {{bound}} {{label}}_pixel ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR12 CR0 ;;
{% if in0_d2 > 4 %}
group:
    {{ pixels('main', cr.pixels) }}
    ADD LR3 LR3 {{cr.run}} ; INC LR12 1 ; BLT.S LR12 {{cr.grouplimit}} group ;;
{% endif %}
    {{ pixels('last', cr.lastpixels) }}
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} batch ;;
    HALT ;;
