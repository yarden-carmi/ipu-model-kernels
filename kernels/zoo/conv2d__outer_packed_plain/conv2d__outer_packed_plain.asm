{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro digit(extra='') %}
 MULT.RC.VE LR0 LR11 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {{extra}} ;;
{% endmacro %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
 DEC LR3 {{padding}} ;;
output_y:
 SET LR6 LR5 ; SET LR4 CR0 ; SET LR15 CR0 ;;
 DEC LR4 {{padding}} ; INC LR15 {{(-padding % pack) * cin}} ;;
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
 SET LR9 LR4 ; SET LR10 LR8 ; SET LR14 LR15 ;;
tap_x:
 {% if padding %}
 BLT.S LR9 CR0 skip_x ;;
 BGE.S LR9 {{cr.input_hw}}.H skip_x ;;
 {% endif %}
 SET LR11 LR14 ; LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% if chunks == 1 and cin <= 4 %}
 {% for i in range(cin) %}
 {{ digit(extra='' if loop.first else '; INC LR11 1') }}
 {% if loop.last %}
 MULT.RC.VE LR0 LR11 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ;;
 {% else %}
 {{ digit() }}
 {% endif %}
 {% endfor %}
 {% else %}
 SET LR12 {{cr.channels}}.H ; DEC LR11 1 ;;
channel:
 {{ digit(extra='; INC LR11 1') }}
 {{ digit(extra='; DEC LR12 1') }}
 {% if chunks > 1 %}
 BEQ LR12 CR0 next_x ;;
 BLT.S LR11 {{cr.lanes}}.H channel ;;
 INC LR10 1 ; SET LR11 CR0 ;;
 DEC LR11 1 ; LD.MULT R0 LR10 {{cr.in0}} ; B channel ;;
 {% else %}
 BNE LR12 CR0 channel ;;
 {% endif %}
 {% endif %}
next_x:
 INC LR9 1 ; SET LR12 LR4 ;;
 INC LR12 {{kw}} ;;
 BGE.S LR9 LR12 next_y ;;
 {% if pack > 1 %}
 INC LR14 {{cin}} ;;
 BLT.S LR14 {{cr.lanes}}.L tap_x ;;
 SET LR14 CR0 ; INC LR10 1 ; B tap_x ;;
 {% else %}
 INC LR10 1 ; B tap_x ;;
 {% endif %}
next_y:
 INC LR7 1 ; SET LR12 LR3 ; ADD LR8 LR8 {{cr.pitch}} ;;
 INC LR12 {{kh}} ;;
 BLT.S LR7 LR12 tap_y ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; DEC LR13 1 ;;
 INC LR2 1 ;;
 BNE LR13 CR0 output_block ;;
 INC LR4 {{stride}} ;;
 BGE.S LR4 {{cr.limits}}.H output_next_y ;;
 {% if pack > 1 %}
 INC LR15 {{stride * cin}} ;;
 BLT.S LR15 {{cr.lanes}}.L output_x ;;
 SUB LR15 LR15 {{cr.lanes}}.L ; INC LR6 1 ; B output_x ;;
 {% else %}
 {% for i in range(0, stride * chunks, 255) %}INC LR6 {{[255, stride * chunks - i]|min}} ;;{% endfor %}
 B output_x ;;
 {% endif %}
output_next_y:
 INC LR3 {{stride}} ;;
 {% for i in range(stride) %}ADD LR5 LR5 {{cr.pitch}} ;;{% endfor %}
 BLT.S LR3 {{cr.limits}}.L output_y ;;
 HALT ;;
{% if padding %}
skip_x:
 ADD LR1 LR1 {{cr.tap}} ; {% if chunks > 1 %}INC LR10 {{chunks - 1}} ;{% endif %} B next_x ;;
skip_y:
 {% for i in range(kw) %}ADD LR1 LR1 {{cr.tap}} ;;{% endfor %}
 B next_y ;;
{% endif %}
