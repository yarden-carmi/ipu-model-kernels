{# Stream a row of input scalars into output-channel vectors. #}
{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ;;
 SET LR15 CR0 ;;
 {{number('LR14', in0_d2)}}
row:
 SET LR8 CR0 ; SET LR9 {{cr.tiles}} ;;
 DEC LR8 1 ;;
tile:
 LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ;;
 MULT.RC.VE LR0 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 SET LR10 LR5 ; SET LR11 CR0 ; SET LR6 LR7 ;;
 DEC LR10 1 ; DEC LR6 1 ;;
 {% for h in range(in0_d1) %}
 {% for chunk in range((in0_d3 + 127) // 128) %}
 LD.MULT R0 LR10 {{cr.in0}} ; INC LR10 1 ;;
 {% set count = [128, in0_d3 - chunk * 128] | min %}
 {{number('LR12', count)}}
head_{{h}}_{{chunk}}:
 LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ;;
 MULT.RC.VE LR0 LR6 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ; INC LR6 1 ;;
 MULT.RC.VE LR0 LR6 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR12 1 ; BNE LR12 CR1 head_{{h}}_{{chunk}} ;;
 {% endfor %}
 SET LR6 LR7 ;;
 DEC LR6 1 ;;
 {{number('LR13', ((in0_d2 + 1) // 2) * ((2 * in0_d3 + 127) // 128) - ((in0_d3 + 127) // 128))}}
 ADD LR10 LR10 LR13 ;;
 {% endfor %}
 BEQ LR9 CR1 last ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR15 ;;
 INC LR15 1 ; DEC LR9 1 ; B tile ;;
last:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR15 ;;
 INC LR15 1 ;;
 SET LR6 LR7 ;;
 {% if in0_d3 == 64 %}
 BEQ LR7 CR0 odd ;;
 SET LR7 CR0 ; SET LR6 CR0 ; INC LR5 1 ; B next ;;
odd:
 {{number('LR7', 64)}}
 SET LR6 LR7 ;;
next:
 {% endif %}
 DEC LR14 1 ; BNE LR14 CR1 row ;;
 HALT ;;
