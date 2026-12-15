{# Stream input scalars through folded output-channel weight vectors. #}
{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
 SET LR6 CR0 ;;
 {{number('LR14', m)}}
row:
 {# Copy the concatenated input, already in output-channel row order. #}
 {% for c in range((in1_d2 + 127) // 128) %}
 LD.MULT R0 LR15 {{cr.in1}} ;;
 MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ; INC LR15 1 ;;
 {% endfor %}
 SET LR8 CR0 ; SET LR9 {{cr.tiles}} ;;
 DEC LR8 1 ;;
tile:
 LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ;;
 MULT.RC.VE LR0 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 SET LR10 LR6 ;;
 DEC LR10 1 ;;
 {% for chunk in range((k + 127) // 128) %}
 LD.MULT R0 LR10 {{cr.in0}} ; INC LR10 1 ;;
 SET LR11 CR0 ;;
 DEC LR11 1 ;;
 {{number('LR12', [128, k - chunk * 128] | min)}}
lane_{{chunk}}:
 LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ;;
 MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ; INC LR11 1 ;;
 MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR12 1 ; BNE LR12 CR1 lane_{{chunk}} ;;
 {% endfor %}
 BEQ LR9 CR1 last ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ; DEC LR9 1 ; B tile ;;
last:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ;;
 {{number('LR13', (k + 127) // 128)}}
 ADD LR6 LR6 LR13 ; DEC LR14 1 ; BNE LR14 CR1 row ;;
 HALT ;;
