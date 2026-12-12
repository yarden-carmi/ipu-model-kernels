{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% macro number(r, n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1, -1, -1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro tap(lane, control='') %}
 {% for digit in range(3) %}
 MULT.RC.VE LR0 {{lane}} 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1{% if loop.last %}{{control}}{% endif %} ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
 DEC LR0 1 ; DEC LR3 1 ;;
 {% for i in range(5) %}
 LD.LUT {{i}} {{cr.lut}} LR0 ; INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
batch:
 SET LR9 LR14 ; SET LR10 LR14 ; SET LR11 CR0 ;;
 {% for i in range((in0_d1 // 128 + 254) // 255) %}INC LR10 {{ [255, in0_d1 // 128 - i*255]|min }} ;;{% endfor %}
 SET LR12 CR0 ;;
 {{number('LR13', in0_d1 % 128)}}
row:
 SET LR2 CR0 ; SET LR4 CR0 ;;
group:
 SET LR1 LR9 ; SET LR5 LR10 ; LD.MULT R0 LR2 {{cr.w}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
 {% for digit in range(2) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
 {% endfor %}
 {% if k // 2 %}
 {{number('LR6', k // 2)}}
pair:
 LD.MULT R0 LR1 {{cr.in0}} ;;
 {{tap('LR12', ' ; INC LR1 ' ~ ((2*in0_d1+127)//128))}}
 LD.MULT R0 LR5 {{cr.in0}} ;;
 {{tap('LR13', ' ; INC LR5 ' ~ ((2*in0_d1+127)//128) ~ ' ; DEC LR6 1 ; BNE LR6 CR1 pair')}}
 {% endif %}
 {% if k % 2 %}LD.MULT R0 LR1 {{cr.in0}} ;; {{tap('LR12')}}{% endif %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ;;
 {% if n % 128 %}BEQ LR4 {{cr.groups}} store_tail ;;{% endif %}
 ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR3 ;;
 BLT.S LR4 {{cr.groups}} group ;;
 {% if n % 128 %}B next_row ;;
store_tail:
 ACTIVATE.QUANTIZE generic {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ;;
next_row:{% endif %}
 INC LR11 1 ; INC LR12 1 ; INC LR13 1 ;;
 {{number('LR15', 128)}}
 BLT.S LR12 LR15 no_wrap0 ;;
 SET LR12 CR0 ; INC LR9 1 ;;
no_wrap0:
 BLT.S LR13 LR15 no_wrap1 ;;
 SET LR13 CR0 ; INC LR10 1 ;;
no_wrap1:
 {{number('LR15', in0_d1)}}
 BLT.S LR11 LR15 row ;;
 {{number('LR15', ((in0_d2+1)//2)*((2*in0_d1+127)//128))}}
 ADD LR14 LR14 LR15 ;;
 BLT.S LR14 {{cr.input_rows}} batch ;;
 HALT ;;
