{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (cin + 127) // 128 %}
{% macro step(reg, n) %}
{% for i in range(0, n|abs, 255) %}{{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255, n|abs-i]|min}} ;;{% endfor %}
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
 SET LR3 LR10 ; SET LR7 CR0 ; SET LR14 {{cr.channels}}.L ;;
 {% else %}
 SET LR3 CR0 ; SET LR7 LR10 ; SET LR14 {{cr.channels}}.L ;;
initial_div:
 BLT.S LR7 {{cr.channels}}.L initial_done ;;
 SUB LR7 LR7 {{cr.channels}}.L ;
 {% if chunks == 1 %}INC LR3 1{% else %}INC LR3 {{chunks}}{% endif %} ; B initial_div ;;
initial_done:
 {% endif %}
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% if padding and chunks == 1 %}
 {# The quotient is the input row and the remainder is already its lane.
    Advance by one spatial plane, correcting the quotient only on carry. #}
 channel:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; ADD LR3 LR3 {{cr.plane_rows}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; {% if h * w % cin %}INC LR7 {{h * w % cin}} ; {% endif %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 BEQ LR14 CR0 next_tap ;;
 {% if h * w % cin %}
 BLT.S LR7 {{cr.channels}}.L channel ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR3 1 ; B channel ;;
 {% else %}
 B channel ;;
 {% endif %}
 {% else %}
 channel:
 {% if padding == 0 %}
 SET LR8 LR7 ; LD.MULT R0 LR3 {{cr.in0}} ;;
 {% else %}
 SET LR8 LR7 ; SET LR0 LR3 ;;
lane_div:
 BLT.S LR8 {{cr.full}}.H lane_done ;;
 DEC LR8 128 ; INC LR0 1 ; B lane_div ;;
lane_done:
 LD.MULT R0 LR0 {{cr.in0}} ;;
 SET LR0 CR0 ;;
 {% endif %}
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 BEQ LR14 CR0 next_tap ;;
 {% if padding == 0 %}
 INC LR7 1 ;;
 BLT.S LR7 {{cr.full}}.H channel ;;
 SET LR7 CR0 ; INC LR3 1 ; B channel ;;
 {% else %}
 {{step('LR3', (h * w // cin) * chunks)}}
 {{step('LR7', h * w % cin)}}
 BLT.S LR7 {{cr.channels}}.L channel ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR3 {{chunks}} ; B channel ;;
 {% endif %}
 {% endif %}
 {% if padding %}skip:
 ADD LR1 LR1 {{cr.channels}}.H ;;
 {% endif %}
next_tap:
 {{step('LR10', chunks if padding == 0 else 1)}}
 INC LR12 1 ; INC LR13 1 ;;
 {% if kw > 1 %}BLT.S LR13 {{cr.taps}}.L tap_x ;;{% endif %}
 {{step('LR6', w * (chunks if padding == 0 else 1))}}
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
 {{step('LR15', stride * (chunks if padding == 0 else 1))}}
 INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.limits}}.L pixel ;;
 SET LR4 CR0 ; INC LR5 {{stride}} ;;
 {{step('LR15', stride * (w - out0_d3) * (chunks if padding == 0 else 1))}}
 BLT.S LR5 {{cr.limits}}.H pixel ;;
 HALT ;;
