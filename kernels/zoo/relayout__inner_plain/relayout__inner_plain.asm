{# out0 layout: d2 along the lanes, 16 items of d1 packed per group, each group 16*C rows
   (C = d2 / 128 row chunks per item). Input rows stream in order; each d0 block of input
   rows (d1*C) is followed by zero slots up to the next full group of 16 items. #}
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
{% set C = (in0_d2 + 127) // 128 %}
{% set zero_rows = ((-in0_d1) % 16) * C %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
{% for i0 in range(in0_d0) %}
{{number('LR9', in0_d1 * C - 1)}}
copy_{{i0}}:
    LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR0 copy_{{i0}} ;;
{% if zero_rows %}
{{number('LR10', zero_rows - 1)}}
zero_{{i0}}:
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR10 1 ; BNE LR10 CR0 zero_{{i0}} ;;
{% endif %}
{% endfor %}
    HALT ;;
