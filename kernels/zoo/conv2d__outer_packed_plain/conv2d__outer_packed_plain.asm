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
 INC LR2 1 ; B patch_y ;;
class_next:
 ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ; INC LR15 1 ; B class_block ;;
patch_y:
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 LR3 ;;
patch_x:
 SET LR1 CR0 ; SET LR15 CR0 ;;
block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; SET LR7 LR6 ; SET LR8 CR0 ;;
 {{ mac('CR0', 'ACC.ADD.FIRST') }}
tap_y:
 SET LR9 LR7 ; SET LR10 LR5 ; SET LR11 CR0 ;;
 DEC LR10 1 ;;
load_pixel_row:
 LD.MULT R0 LR9 {{cr.in0}} ;;
tap_x:
 {% for c in range(cin) %}
 {{ mac('LR10', extra='; INC LR10 1' ~ ('; INC LR11 1' if loop.last else '')) }}
 {% endfor %}
 BGE.S LR11 {{cr.kw}} end_tap_y ;;
 BLT.S LR10 {{cr.lane_bounds}}.H tap_x ;;
 SET LR10 CR0 ; INC LR9 1 ; B wrap_pixel_row ;;
end_tap_y:
 INC LR8 1 ; ADD LR7 LR7 {{cr.pitch}} ; BLT.S LR8 {{cr.kh_minus_one}} tap_y ;;
 BLT.S LR15 LR13 more_blocks ;;
 ACTIVATE.QUANTIZE {{act}} {{tail}} {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
 INC LR4 1 ; BGE.S LR4 {{cr.nx_minus_one}} next_y ;;
 {% if stride * cin <= 255 %}
 INC LR5 {{stride * cin}} ;;
 {% endif %}
 BLT.S LR5 {{cr.lane_bounds}}.L patch_x ;;
 SUB LR5 LR5 {{cr.lane_bounds}}.L ; INC LR6 1 ; B patch_x ;;
next_y:
 INC LR12 1 ; ADD LR3 LR3 {{cr.patch_pitch}} ; BLT.S LR12 LR14 patch_y ;;
 HALT ;;
more_blocks:
 ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{cr.out0}} LR2 ; INC LR15 1 ;;
 INC LR2 1 ; B block ;;
wrap_pixel_row:
 DEC LR10 1 ; B load_pixel_row ;;
