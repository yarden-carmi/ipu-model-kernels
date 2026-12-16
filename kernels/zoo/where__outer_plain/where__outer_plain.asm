{% macro number(reg, value) %}
  SET {{reg}} CR0 ;;
  {% for bit in range(value.bit_length() - 1, -1, -1) %}
  {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
  {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
  {% endfor %}
{% endmacro %}
  SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
  SET LR5 CR0 ;;
  INC LR4 1 ;;
  INC LR5 2 ;;
  {{number('LR7', out0_d3)}}
row:
  LD.MULT R0 LR2 {{cr.in0}} ;;
  MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
  ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR3 ;;
  MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ;;
  ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR4 ;;
  LD.MULT R0 LR3 {{cr.work}} ;;
  MULT.VE LR0 {{cr.sixth}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.work}} ;;
  MULT.VE LR0 {{cr.sixth}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
  ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR5 ;;
  LD.MULT.CYCLIC LR5 {{cr.work}} LR0 ;;
  LD.MULT R0 LR2 {{cr.const0}} ;;
  MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.in1}} ;;
  MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ;;
  MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
  ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
  INC LR2 1 ;;
  BLT.S LR2 LR7 row ;;
  HALT ;;
