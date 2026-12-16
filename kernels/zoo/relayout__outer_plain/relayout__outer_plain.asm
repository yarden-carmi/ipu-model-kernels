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
{% set P = [in0_d2, [1, 128 // in0_d3] | max] | min %}
{% set C = (in0_d1 + 127) // 128 %}
{% macro group(label, count, tail) %}
{% for row in range((count * in0_d3 + 127) // 128) %}
    {% set start = row * 128 %}
    {% set countrow = [128, count * in0_d3 - start] | min %}
    SET LR5 LR6 ;;
    {% if start %}{{number('LR8', start * C)}} ADD LR5 LR5 LR8 ;;{% endif %}
    SET LR7 CR0 ; SUB LR5 LR5 CR7 ;;
    DEC LR7 1 ; LD.MULT R0 LR5 CR2 ; ADD LR5 LR5 CR7 ;;
    {% if countrow > 1 %}
    {{number('LR8', countrow - 2)}}
{{label}}_{{row}}:
    MULT.EE LR3 CR1 0 LR0 CR10.L CR4.L ; AGG.SUM.FIRST LR7 CR10.L ; LD.MULT R0 LR5 CR2 ; ADD LR5 LR5 CR7 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR0 {{label}}_{{row}} ;;
    {% endif %}
    MULT.EE LR3 CR1 0 LR0 CR10.L CR4.L ; AGG.SUM.FIRST LR7 CR10.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{'CR8' if countrow == 128 else tail}}.L CR5.L CR3 LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    {{number('LR13', in0_d1)}}
channel:
    SET LR6 LR11 ;;
{% if in0_d2 // P %}
    {{number('LR9', in0_d2 // P - 1)}}
groups:
    {{group('full', P, 'CR6')}}
    ADD LR6 LR6 CR13 ; DEC LR9 1 ; BNE LR9 CR0 groups ;;
{% endif %}
{% if in0_d2 % P %}
    {{group('last', in0_d2 % P, 'CR14')}}
{% endif %}
    INC.MODP2 LR3 CR1 7 ; INC LR12 1 ;;
    BNE LR3 CR0 nocarry ;;
    INC LR11 1 ;;
nocarry:
    BLT.S LR12 LR13 channel ;;
    HALT ;;
