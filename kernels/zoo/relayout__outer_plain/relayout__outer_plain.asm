{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% if n <= 255 %}
 {% if n %}INC {{r}} {{n}} ;;{% endif %}
 {% else %}
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
{% endmacro %}
{% set G = in0_d2 // 64 %}
{% set R = in0_d2 % 64 %}
{% macro elems(label, count) %}
    SET LR7 CR0 ; SUB LR5 LR5 CR12 ;;
    DEC LR7 1 ; LD.MULT R0 LR5 CR2 ; ADD LR5 LR5 CR12 ;;
{% if count > 1 %}
    {{number('LR8', count - 2)}}
{{label}}:
    MULT.EE LR3 CR1 0 LR0 CR10.L CR4.L ; AGG.SUM.FIRST LR7 CR10.L ; LD.MULT R0 LR5 CR2 ; ADD LR5 LR5 CR12 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR0 {{label}} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 CR10.L CR4.L ; AGG.SUM.FIRST LR7 CR10.L ; INC LR7 1 ; ADD LR5 LR5 CR12 ;;
{% endmacro %}
{% macro row(label, count, ds) %}
    SET LR5 LR6 ;;
{{elems(label, count)}}
    ACTIVATE.QUANTIZE identity {{ds}}.L CR5.L CR3 LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;;
    {{number('LR13', in0_d1)}}
    {{number('LR14', in0_d3 - 1)}}
    SET LR11 CR0 ;;
channel:
    SET LR4 LR11 ; SET LR10 CR0 ;;
wcol:
    SET LR6 LR4 ;;
{% if G %}
    {{number('LR9', G - 1)}}
groups:
    {{row('g_full', 64, 'CR8')}}
    ADD LR6 LR6 CR13 ; DEC LR9 1 ; BNE LR9 CR0 groups ;;
{% endif %}
{% if R %}
    {{row('g_part', R, 'CR6')}}
{% endif %}
    ADD LR4 LR4 CR7 ; INC LR10 1 ; BLT.S LR10 LR14 wcol ;;
    INC.MODP2 LR3 CR1 7 ; INC LR12 1 ;;
    BNE LR3 CR0 nocarry ;;
    INC LR11 1 ;;
nocarry:
    BLT.S LR12 LR13 channel ;;
    HALT ;;
