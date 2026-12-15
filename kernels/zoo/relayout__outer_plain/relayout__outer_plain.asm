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
{% set RP = ((28 * in0_d3 + 895) // 896) * 7 %}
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
{% macro group(label, count, tail) %}
{% set f = count // 128 %}
{% set p = count % 128 %}
{% if f %}
{% if f <= 32 %}
{% for i in range(f) %}
    {{elems(label ~ '_full_' ~ i, 128)}}
    ACTIVATE.QUANTIZE identity CR8.L CR5.L CR3 LR1 ; INC LR1 1 ;;
{% endfor %}
{% else %}
    {{number('LR6', f - 1)}}
{{label}}_rows:
    {{elems(label ~ '_full', 128)}}
    ACTIVATE.QUANTIZE identity CR8.L CR5.L CR3 LR1 ; INC LR1 1 ; DEC LR6 1 ; BNE LR6 CR0 {{label}}_rows ;;
{% endif %}
{% endif %}
{% if p %}
    {{elems(label ~ '_part', p)}}
    ACTIVATE.QUANTIZE identity {{tail}}.L CR5.L CR3 LR1 ; INC LR1 1 ;;
{% endif %}
{% set z = RP - f - (1 if p else 0) %}
{% if z %}
    {{number('LR6', z - 1)}}
{{label}}_zeros:
    ACTIVATE.QUANTIZE identity CR9.L CR5.L CR3 LR1 ; INC LR1 1 ; DEC LR6 1 ; BNE LR6 CR0 {{label}}_zeros ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;;
    {{number('LR13', in0_d1)}}
    {{number('LR14', in0_d0 - 1)}}
    SET LR11 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR2 LR11 ; SET LR10 CR0 ;;
batch:
    SET LR5 LR2 ;;
{% if in0_d2 // 28 %}
    {{number('LR9', in0_d2 // 28 - 1)}}
groups:
    {{group('whole', 28 * in0_d3, 'CR6')}}
    DEC LR9 1 ; BNE LR9 CR0 groups ;;
{% endif %}
{% if in0_d2 % 28 %}
    {{group('last', (in0_d2 % 28) * in0_d3, 'CR11')}}
{% endif %}
    ADD LR2 LR2 CR13 ; INC LR10 1 ; BLT.S LR10 LR14 batch ;;
    INC.MODP2 LR3 CR1 7 ; INC LR12 1 ;;
    BNE LR3 CR0 nocarry ;;
    INC LR11 1 ;;
nocarry:
    BLT.S LR12 LR13 channel ;;
    HALT ;;
