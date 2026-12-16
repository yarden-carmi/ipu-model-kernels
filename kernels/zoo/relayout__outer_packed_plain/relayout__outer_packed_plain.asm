{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
 DEC LR1 1 ; DEC LR0 1 ; SET LR15 CR0 ;;
 {{number('LR6', 0x03020100)}}
 {{number('LR7', 0x07060504)}}
row:
 SET LR2 LR6 ; SET LR3 LR7 ; SET LR4 LR6 ;;
 SET LR5 LR7 ;;
 {% for block in range(4) %}
 LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1 ;;
 {% for sub in range(4) %}
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if not loop.first %}; ADDBI LRD2 8 {% endif %} {% if block or not loop.first %}; ADDBI LRD4 8 {% endif %} ;;
 {% endfor %}
 {% if not loop.last %}
 SET LR2 LR6 ; SET LR3 LR7 ;;
 {% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.last_row}} row ;;
 HALT ;;
