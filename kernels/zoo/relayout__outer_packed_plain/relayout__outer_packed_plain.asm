{# Input row (i0,i1,i2) holds i3 at lanes 0..d3-1; the output row (o0,o1,o2) holds o3 at the same
   lanes, rows in the same order: each row is copied once, its lanes past d3 stored as zero by the
   ds half. One runtime loop over all rows. #}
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
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
{{number('LR9', in0_d0 * in0_d1 * in0_d2)}}
copy:
    LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 copy ;;
    HALT ;;
