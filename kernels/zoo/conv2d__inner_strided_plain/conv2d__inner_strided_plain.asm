{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0|default('identity') %}
{% macro mac(src, acc='ACC.ADD', extra='') %}
 MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{qi}} ; {{acc}} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {{extra}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR6 CR0 ; SET LR15 CR0 ; SET LR12 CR0 ;;
class_block:
 LD.MULT.CYCLIC LR2 {{cr.token}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; BLT.S LR15 LR13 class_next ;;
 ACTIVATE.QUANTIZE {{act}} {{tail}} {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ; INC LR12 1 ; SET LR15 CR0 ; BLT.S CR0 LR12 patch_start ;;
 B class_block ;;
patch_start:
 SET LR12 CR0 ; B patch_y ;;
class_next:
 ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ; INC LR15 1 ; B class_block ;;
patch_y:
 SET LR4 CR0 ; SET LR5 LR3 ; SET LR6 CR0 ;;
patch_x:
 SET LR1 CR0 ; SET LR15 CR0 ;;
block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; SET LR7 LR6 ; SET LR8 CR0 ;;
  {{ mac('CR1', 'ACC.ADD.FIRST') }}
  {% if cin == 1 and in0_d2 == 128 %}
  SET LR9 LR6 ;;
  DEC LR9 1 ;;
  {% for x in range(kw) %}
  LD.MULT R0 LR9 {{cr.in0}} ; INC LR9 1 ; SET LR10 LR5 ;;
  {% for y in range(kh) %}
  MULT.RC.VE LR0 LR10 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 {% if y %}; INC LR10 1 {% endif %}; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
  {% endfor %}
  {% endfor %}
  {% else %}
tap_y:
 SET LR9 LR7 ; ADD LR10 LR5 LR8 ; SET LR11 CR0 ;;
 {% if in0_d2 > 128 %}
 BLT.S LR10 {{cr.lane_bounds}}.L lane_ready ;;
 DEC LR10 128 ; INC LR9 1 ;;
 lane_ready:
 {% endif %}
 DEC LR9 {{ (in0_d2 + 127) // 128 }} ;;
 {% for x in range(kw) %}
 LD.MULT R0 LR9 {{cr.in0}} ; INC LR9 {{ (in0_d2 + 127) // 128 }} ;;
 {% for c in range(cin) %}
 {{ mac('LR10') }}
 {% endfor %}
 {% endfor %}
  INC LR8 1 ; BLT.S LR8 {{cr.kh_minus_one}} tap_y ;;
  {% endif %}
 BLT.S LR15 LR13 more_blocks ;;
 ACTIVATE.QUANTIZE {{act}} {{tail}} {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
 INC LR4 1 ; BGE.S LR4 {{cr.nx_minus_one}} next_y ;;
 INC LR6 {{stride * ((in0_d2 + 127) // 128)}} ; B patch_x ;;
next_y:
 INC LR12 1 ; INC LR3 {{stride}} ; BLT.S LR12 LR14 patch_y ;;
 HALT ;;
more_blocks:
 ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{cr.out0}} LR2 ; INC LR15 1 ;;
 INC LR2 1 ; B block ;;
