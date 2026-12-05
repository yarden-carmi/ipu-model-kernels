{% set ib = (in0_d1 + 127) // 128 %}
{% macro offset(reg, val) %}
{% for i in range(0, val|abs, 255) %}
  {{ 'INC' if val > 0 else 'DEC' }} {{ reg }} {{ [255, (val|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro init() %}
  SET LR10 LR4 ;;
  LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
  INC LR10 1 ;;
  MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
  MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
  INC LR13 128 ;;
channel:
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
  SET LR6 CR0 ; SET LR14 CR0 ;;
  {{ offset('LR0', -padding) }}
  {{ offset('LR1', -padding) }}
  {{ offset('LR2', -padding * (in0_d3 + 1) * ib) }}
  {{ init() }}
pixel:
  SET LR10 LR4 ;;
  INC LR10 1 ;;
{% for y in range(kh) %}
{% for x in range(kw) %}
  SET LR7 LR0 ; SET LR8 LR1 ; SET LR9 LR2 ;;
  {{ offset('LR7', y) }}
  {{ offset('LR8', x) }}
  {{ offset('LR9', (y * in0_d3 + x) * ib) }}
  BLT.S LR7 CR0 skip_{{y}}_{{x}} ;;
  BGE.S LR7 {{ cr.height }} skip_{{y}}_{{x}} ;;
  BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
  BGE.S LR8 {{ cr.width }} skip_{{y}}_{{x}} ;;
{% for c in range(ib) %}
  LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR10 1 ;;
  LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
  MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ; INC LR10 1 ;;
  MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR9 1 ;;
{% endfor %}
  B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
  {{ offset('LR10', 2 * ib) }}
end_{{y}}_{{x}}:
{% endfor %}
{% endfor %}
  INC LR6 1 ; INC LR14 1 ; {{ offset('LR1', stride) }}
  {{ offset('LR2', stride * ib) }}
  BLT.S LR1 {{ cr.xend }} no_row_wrap ;;
  SET LR1 CR0 ;;
  {{ offset('LR1', -padding) }}
  {{ offset('LR0', stride) }}
  {{ offset('LR2', stride * ib * (in0_d3 - out0_d3)) }}
no_row_wrap:
  BGE.S LR14 {{ cr.pixels }} last_store ;;
  BLT.S LR6 LR13 pixel ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
  INC LR5 1 ; SET LR6 CR0 ;;
  {{ init() }}
  B pixel ;;
last_store:
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
  INC LR5 1 ; INC LR3 1 ;;
  {{ offset('LR4', 2 * (1 + kh * kw * ib)) }}
  BLT.S LR3 {{ cr.channels }} channel ;;
  HALT ;;
