{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro step(reg, n) %}
{% for block in range(0, n|abs, 8160) %}
{% for i in range(block, [block + 8160, n|abs]|min, 255) %}{{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255, n|abs-i]|min}} ;;{% endfor %}
{% endfor %}
{% endmacro %}
 SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR15 CR0 ;;
 {{step('LR15', -padding * (w + 1))}}
pixel:
 SET LR1 CR0 ;;
block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR15 ; SET LR9 CR0 ;;
 SET LR11 LR5 ;;
 {{step('LR11', -padding)}}
tap_y:
 SET LR10 LR6 ; SET LR13 CR0 ; SET LR12 LR4 ;;
 {{step('LR12', -padding)}}
tap_x:
 {% if padding %}
 BLT.S LR11 CR0 skip ;;
 BGE.S LR11 {{cr.bounds}}.H skip ;;
 BLT.S LR12 CR0 skip ;;
 BGE.S LR12 {{cr.bounds}}.L skip ;;
 {% endif %}
 {% if padding == 0 %}
 SET LR3 CR0 ; SET LR7 LR10 ;;
 spatial_linear:
 BEQ LR7 CR0 spatial_ready ;;
 ADD LR3 LR3 {{cr.channels}}.L ; DEC LR7 1 ; B spatial_linear ;;
 spatial_ready:
 {% else %}
 SET LR3 LR10 ;;
 {% endif %}
 SET LR14 {{cr.channels}}.L ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
channel:
 {# The view is contiguous NCHW over the stored [N, HW, C] tensor. #}
 SET LR7 LR3 ; SET LR8 CR0 ; SET LR0 CR0 ;;
 {{step('LR0', 16 * cin)}}
divide_channel_fast:
 BLT.S LR7 LR0 divide_channel ;;
 SUB LR7 LR7 LR0 ; INC LR8 16 ; B divide_channel_fast ;;
divide_channel:
 BLT.S LR7 {{cr.channels}}.L divided_channel ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR8 1 ; B divide_channel ;;
divided_channel:
 SET LR0 CR0 ;;
pair_16:
 BLT.S LR7 {{cr.packed_pitch}}.H pair_channel ;;
 DEC LR7 16 ; ADD LR0 LR0 {{cr.plane_rows}}.H ;;
 B pair_16 ;;
pair_channel:
 BLE.S LR7 CR1 pair_done ;;
 DEC LR7 2 ; ADD LR0 LR0 {{cr.packed_pitch}}.L ; B pair_channel ;;
pair_done:
 BEQ LR7 CR0 even_channel ;;
 {{step('LR8', in0_d1)}}
even_channel:
 BLT.S LR8 {{cr.full}}.H input_ready ;;
 DEC LR8 128 ; INC LR0 1 ; B even_channel ;;
input_ready:
 LD.MULT R0 LR0 {{cr.in0}} ;;
 SET LR0 CR0 ;;
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% if padding == 0 %}
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% else %}
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; ADD LR3 LR3 {{cr.plane_rows}}.L ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% endif %}
 BNE LR14 CR0 channel ;;
 B next_tap ;;
 {% if padding %}
skip:
 ADD LR1 LR1 {{cr.channels}}.H ;;
 {% endif %}
next_tap:
 INC LR10 1 ; INC LR12 1 ; INC LR13 1 ;;
 {% if kw > 1 %}BLT.S LR13 {{cr.taps}}.L tap_x ;;{% endif %}
 {{step('LR6', w)}}
 INC LR11 1 ; INC LR9 1 ;;
 {% if kh > 1 %}BLT.S LR9 {{cr.taps}}.H tap_y ;;{% endif %}
 {% if cout > 128 and cout % 128 %}
 BEQ LR1 {{cr.weights_end}} last ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
last:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}stored:{% endif %}
 INC LR2 1 ; BLT.S LR1 {{cr.weights_end}} block ;;
 {{step('LR15', stride)}}
 INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.limits}}.L pixel ;;
 SET LR4 CR0 ; INC LR5 {{stride}} ;;
 {{step('LR15', stride * (w - out0_d3))}}
 BLT.S LR5 {{cr.limits}}.H pixel ;;
 HALT ;;
