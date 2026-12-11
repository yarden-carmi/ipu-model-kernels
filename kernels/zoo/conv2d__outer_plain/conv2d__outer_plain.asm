{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{# The outer spatial axis is width; the inner spatial axis is height. #}
{% set ky = kw %}
{% set kx = kh %}
{% set reuse_row = cin <= 4 and 2 <= kx <= 12 %}
{% macro digit(extra='') %}
 MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {{extra}} ;;
{% endmacro %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
 DEC LR3 {{padding}} ;;
output_y:
 SET LR6 LR5 ; SET LR4 CR0 ; SET LR15 CR0 ;;
 DEC LR4 {{padding}} ; INC LR15 {{(-padding) % 128}} ;;
output_x:
 SET LR1 CR0 ; SET LR13 {{cr.channels}}.L ;;
output_block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ;;
 SET LR7 LR3 ; SET LR8 LR6 ;;
tap_y:
 {% if padding %}
 BLT.S LR7 CR0 skip_y ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_y ;;
 {% endif %}
 {% if reuse_row %}
 {# Keep each channel's input row resident across the horizontal taps.
    The weights retain their x-major order for the boundary path. #}
 {% if padding %}
 BLT.S LR4 CR0 tap_y_edges ;;
 SET LR12 LR4 ;;
 INC LR12 {{kx - 1}} ;;
 BGE.S LR12 {{cr.input_hw}}.H tap_y_edges ;;
 {% endif %}
 SET LR12 LR15 ; SET LR9 LR1 ; SET LR11 LR8 ;;
 INC LR12 {{kx - 1}} ;;
 BGE.S LR12 {{cr.lanes}}.H tap_y_edges ;;
 {% for c in range(cin) %}
 SET LR14 LR15 ; LD.MULT R0 LR11 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if not loop.last %}; INC LR9 2 ; ADD LR11 LR11 {{cr.plane}}{% endif %} ;;
 {% for x in range(kx) %}
 {{ digit() }}
 MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD {% if not loop.last %}; INC LR1 {{2 * cin - 1}} ; INC LR14 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% elif c + 1 < cin %}; SET LR1 LR9{% else %}; INC LR1 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 B next_y ;;
tap_y_edges:
 {% endif %}
 SET LR9 LR4 ; SET LR10 LR8 ; SET LR14 LR15 ;;
 {% if cin <= 32 %}
 SET LR12 LR4 ;;
 INC LR12 {{kx - 1}} ;;
 {% endif %}
tap_x:
 {% if padding %}
 BLT.S LR9 CR0 skip_x ;;
 BGE.S LR9 {{cr.input_hw}}.H skip_x ;;
 {% endif %}
 {# Keep the spatial row pointer intact while walking the channel planes. #}
 SET LR11 LR10 ; LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if cin > 32 %}; SET LR12 {{cr.channels}}.H {% endif %} ;;
 {% if cin <= 32 %}
 {% for c in range(cin) %}
 {{ digit() }}
 {{ digit() }}
 {% if not loop.last %}
 ADD LR11 LR11 {{cr.plane}} ; LD.MULT R0 LR11 {{cr.in0}} ;;
 {% endif %}
 {% endfor %}
 {% else %}
 channel:
 {{ digit() }}
  {# The branch sees the trip count before DEC; issue it with the MAC. #}
  {{ digit(extra='; DEC LR12 1 ; ADD LR11 LR11 ' ~ cr.plane ~ ' ; BEQ LR12 CR1 next_x') }}
  LD.MULT R0 LR11 {{cr.in0}} ; B channel ;;
 {% endif %}
next_x:
 {% if cin <= 32 %}
 INC LR9 1 ; INC LR14 1 ; BGE.S LR9 LR12 next_y ;;
 {% else %}
 INC LR9 1 ; SET LR12 LR4 ;;
 INC LR12 {{kx}} ;;
 BGE.S LR9 LR12 next_y ;;
 INC LR14 1 ;;
 {% endif %}
 BLT.S LR14 {{cr.lanes}}.H tap_x ;;
 SET LR14 CR0 ; INC LR10 1 ; B tap_x ;;
next_y:
 INC LR7 1 ; SET LR12 LR3 ; ADD LR8 LR8 {{cr.pitch}} ;;
 INC LR12 {{ky}} ;;
 BLT.S LR7 LR12 tap_y ;;
 DEC LR13 1 ;;
 {% if cout > 128 and cout % 128 %}
 BEQ LR13 CR0 store_tail ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B store_done ;;
store_tail:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}store_done:{% endif %}
 INC LR2 1 ;;
 BNE LR13 CR0 output_block ;;
 INC LR4 {{stride}} ;;
 BGE.S LR4 {{cr.limits}}.H output_next_y ;;
 INC LR15 {{stride}} ;;
 BLT.S LR15 {{cr.lanes}}.H output_x ;;
 SUB LR15 LR15 {{cr.lanes}}.H ; INC LR6 1 ; B output_x ;;
output_next_y:
 INC LR3 {{stride}} ;;
 {% for i in range(stride) %}ADD LR5 LR5 {{cr.pitch}} ;;{% endfor %}
 BLT.S LR3 {{cr.limits}}.L output_y ;;
 HALT ;;
{% if padding %}
skip_x:
 ADD LR1 LR1 {{cr.tap}} ; B next_x ;;
skip_y:
 {% for i in range(kx) %}ADD LR1 LR1 {{cr.tap}} ;;{% endfor %}
 B next_y ;;
{% endif %}
