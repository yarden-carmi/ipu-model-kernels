{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
 DEC LR0 1 ; DEC LR1 1 ;;
 {{number('LR3', in0_d0 * in0_d1 - 1)}}
 {{number('LR4', (in0_d2 + 127) // 128 - 1)}}
 SET LR2 CR0 ;;
row:
 {% if in0_d2 // 128 %}
 LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1 ;;
 {% if in0_d2 // 128 > 1 %}
 {% if in0_d2 // 128 <= 32 %}
 {% for i in range(in0_d2 // 128 - 1) %}
 MULT.VE LR2 CR1 0 LR2 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{cr.in0}} ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR0 1 ; INC LR1 1 ;;
 {% endfor %}
 {% else %}
 SET LR7 CR0 ;;
 {{number('LR5', in0_d2 // 128 - 2)}}
chunk:
 MULT.VE LR2 CR1 0 LR2 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{cr.in0}} ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR0 1 ; INC LR1 1 ; INC LR7 1 ; BLT.S LR7 LR5 chunk ;;
 {% endif %}
 {% endif %}
 MULT.VE LR2 CR1 0 LR2 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 {% if in0_d2 % 128 %}; LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1{% endif %} ;;
 {% endif %}
 {% if in0_d2 % 128 %}
 {% if not in0_d2 // 128 %}LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1 ;;{% endif %}
 MULT.VE LR2 CR1 0 LR2 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
 {% endif %}
 {% if ((in0_d2 + 127) // 128) % 2 %}
 MULT.VE LR2 CR0 0 LR2 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 LR3 row ;;
 {% else %}
 INC LR6 1 ; BLT.S LR6 LR3 row ;;
 {% endif %}
 HALT ;;
