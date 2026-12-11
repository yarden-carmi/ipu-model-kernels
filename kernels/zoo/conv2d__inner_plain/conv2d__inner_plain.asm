{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set reuse_row = cin <= 4 and 2 <= kw <= 12 %}
{% set right_edge = (out0_d3 - 1) * stride - padding + kw > in0_d3 %}
{% set bottom_edge = (out0_d2 - 1) * stride - padding + kh > in0_d2 %}
{% set fast = cin <= 4 and cout <= 128 and stride == 4 and padding == 3 and kw == 7 and kh > padding and not right_edge and not bottom_edge %}
{% if fast %}
{# Each y iteration streams channel-major coefficient pairs. Select the
   left-padded or row-crossing schedule once per output pixel. #}
{% macro scan(kind) %}
{% set first = 3 if kind == 'left' else 0 %}
{% if first %}
 INC LR8 1 ; INC LR1 {{2 * first}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
{% else %}
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
{% endif %}
{{kind}}_y:
{% for c in range(cin) %}
 {% if loop.first %}
 SET LR11 LR8 ; {{ 'SET LR14 CR0' if first else 'SET LR14 LR15' }} ; ADD LR8 LR8 {{cr.pitch}} ; LD.MULT R0 LR11 {{cr.in0}} ;;
 {% else %}
 ADD LR11 LR11 {{cr.plane}} ; {{ 'SET LR14 CR0' if first else 'SET LR14 LR15' }} ; LD.MULT R0 LR11 {{cr.in0}} ;;
 {% endif %}
 {% if kind == 'cross' %}
 ADD LR9 LR11 CR1 ; LD.MULT R1 LR9 {{cr.in0}} ;;
 {% endif %}
 {% set last_channel = loop.last %}
 {% for x in range(first, kw) %}
 MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 {{1 + 2 * first if loop.last else 1}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if not loop.last %}; INC LR14 1{% elif last_channel %}; INC LR7 1 ; BLT.S LR7 LR12 {{kind}}_y{% endif %} ;;
 {% endfor %}
{% endfor %}
 B fast_store ;;
{% endmacro %}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
 DEC LR3 {{padding}} ; INC LR13 {{128 - padding}} ;;
fast_y:
 SET LR6 LR5 ; SET LR12 LR3 ;;
 {# LR4 starts at -padding on every output row. #}
 SET LR4 CR0 ; SET LR15 CR0 ; INC LR12 {{kh - 1}} ;;
 DEC LR4 {{padding}} ; INC LR15 {{128 - padding}} ;;
fast_x:
 SET LR1 CR0 ; SET LR7 LR3 ; SET LR8 LR6 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; BGE.S LR7 CR0 fast_dispatch ;;
fast_top:
 INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}} ; INC LR1 {{2 * kw * cin}} ;;
 BLT.S LR7 CR0 fast_top ;;
fast_dispatch:
 BLT.S LR4 CR0 fast_left ;;
 BEQ LR15 LR13 fast_cross ;;
 {{ scan('main') }}
fast_left:
 {{ scan('left') }}
fast_cross:
 {{ scan('cross') }}
fast_store:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR4 {{stride}} ; INC LR15 {{stride}} ;;
 INC LR2 1 ; BGE.S LR4 {{cr.limits}}.H fast_next_y ;;
 BLT.S LR15 {{cr.lanes}}.H fast_x ;;
 SUB LR15 LR15 {{cr.lanes}}.H ; INC LR6 1 ; B fast_x ;;
fast_next_y:
 INC LR3 {{stride}} ;;
 {% for i in range(stride) %}ADD LR5 LR5 {{cr.pitch}} ;;{% endfor %}
 BLT.S LR3 {{cr.limits}}.L fast_y ;;
 HALT ;;
{% else %}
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
 {% endif %}
 {% if bottom_edge %}
 BGE.S LR7 {{cr.input_hw}}.L skip_y ;;
 {% endif %}
 {% if reuse_row %}
 {# Keep each channel row in R0 across all horizontal taps that fit in it.
    Retain x-major weights and use the scalar path at image or row edges. #}
 {% if padding %}
 BLT.S LR4 CR0 tap_y_edges ;;
 {% endif %}
 {% if right_edge %}
 SET LR12 LR4 ;;
 INC LR12 {{kw - 1}} ;;
 BGE.S LR12 {{cr.input_hw}}.H tap_y_edges ;;
 {% endif %}
 SET LR12 LR15 ; SET LR9 LR1 ; SET LR11 LR8 ;;
 INC LR12 {{kw - 1}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 BGE.S LR12 {{cr.lanes}}.H tap_y_edges ;;
 {% for c in range(cin) %}
 SET LR14 LR15 ; LD.MULT R0 LR11 {{cr.in0}} ;;
 {% for x in range(kw) %}
 {{ digit('; INC LR9 2 ; ADD LR11 LR11 ' ~ cr.plane if x == 0 and c + 1 < cin else '') }}
 MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD {% if not loop.last %}; INC LR1 {{2 * cin - 1}} ; INC LR14 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% elif c + 1 < cin %}; SET LR1 LR9 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% else %}; INC LR1 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 B next_y ;;
 tap_y_edges:
 {% endif %}
 SET LR9 LR4 ; SET LR10 LR8 ; SET LR14 LR15 ;;
 {% if cin <= 32 %}
 SET LR12 LR4 ;;
 INC LR12 {{kw - 1}} ;;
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
 {{ digit(extra='; DEC LR12 1') }}
 BEQ LR12 CR0 channel_done ;;
 ADD LR11 LR11 {{cr.plane}} ; LD.MULT R0 LR11 {{cr.in0}} ; B channel ;;
 channel_done:
 NOP ;;
 {% endif %}
next_x:
 {% if cin <= 32 %}
 INC LR9 1 ; INC LR14 1 ; BGE.S LR9 LR12 next_y ;;
 {% else %}
 INC LR9 1 ; SET LR12 LR4 ;;
 INC LR12 {{kw}} ;;
 BGE.S LR9 LR12 next_y ;;
 INC LR14 1 ;;
 {% endif %}
 BLT.S LR14 {{cr.lanes}}.H tap_x ;;
 SET LR14 CR0 ; INC LR10 1 ; B tap_x ;;
next_y:
 INC LR7 1 ; SET LR12 LR3 ; ADD LR8 LR8 {{cr.pitch}} ;;
 INC LR12 {{kh}} ;;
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
{% endif %}
{% if padding or bottom_edge %}
 skip_y:
 {% for i in range(kw) %}ADD LR1 LR1 {{cr.tap}} ;;{% endfor %}
 B next_y ;;
{% endif %}
{% endif %}
