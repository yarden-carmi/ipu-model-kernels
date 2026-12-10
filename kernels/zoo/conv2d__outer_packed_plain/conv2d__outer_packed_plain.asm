{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set packed_run = pack > 1 and not padding %}
{# Packed input starts at multiples of stride. Only emit a row crossing
   check at taps that can land on a pack boundary. #}
{% set alignment = 32 if stride % 32 == 0 else 16 if stride % 16 == 0 else 8 if stride % 8 == 0 else 4 if stride % 4 == 0 else 2 if stride % 2 == 0 else 1 %}
{% macro digit(acc='ADD', extra='') %}
    MULT.RC.VE LR0 LR11 0 LR0 {{full}} {{qi}} ; ACC.{{acc}} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {{extra}} ;;
{% endmacro %}
{% macro pair(first=false) %}
    LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.{{'ADD.FIRST' if first else 'ADD'}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ;;
{% endmacro %}
{% macro store(tag) %}
    {% if cout % 128 and cout > 128 %}
    BEQ LR13 CR1 tail_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B done_{{tag}} ;;
tail_{{tag}}:
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full}}.{{'H' if cout % 128 else 'L'}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
done_{{tag}}:
    INC LR2 1 ; DEC LR13 1 ;;
{% endmacro %}

{% if out0_d1 > ox * oy %}
    SET LR13 {{cr.channels}}.L ;;
class_block:
    {{ pair(true) }}
    {{ store('class') }}
    {% if ob > 1 %}
    BNE LR13 CR0 class_block ;;
    {% endif %}
{% endif %}
    SET LR5 {{cr.origin}} ; DEC LR3 {{padding}} ;;
{% if packed_run and kw > alignment %}
    SET LR14 {{cr.lanes}}.L ;;
    DEC LR14 1 ;;
{% endif %}
output_y:
    SET LR6 LR5 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    DEC LR4 {{padding}} ; INC LR15 {{(-padding % pack) * cin}} ;;
output_x:
    SET LR1 {{cr.channels}}.L ; SET LR13 {{cr.channels}}.L ;;
    ADD LR1 LR1 {{cr.channels}}.L ;;
output_block:
    {{ pair(true) }}
    SET LR7 LR3 ; SET LR8 LR6 ;;
    {% if packed_run %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;{% endif %}
tap_y:
    {% if packed_run %}
    SET LR10 LR8 ; SET LR11 LR15 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    DEC LR11 1 ; ADD LR8 LR8 {{cr.pitch}} ; SET LR12 LR3 ;;
    INC LR12 {{kh - 1}} ;;
    {% for x in range(kw) %}
    {% for c in range(cin) %}
    {{ digit(extra='; INC LR11 1') }}
    {% if x == kw - 1 and loop.last %}
    {{ digit(extra='; INC LR7 1 ; BLT.S LR7 LR12 tap_y') }}
    {% else %}
    {{ digit() }}
    {% endif %}
    {% endfor %}
    {% if x < kw - 1 and (x + 1) % alignment == 0 %}
    BLT.S LR11 LR14 packed_continue_{{x}} ;;
    INC LR10 1 ; SET LR11 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    DEC LR11 1 ;;
packed_continue_{{x}}:
    {% endif %}
    {% endfor %}
    {% else %}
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
    DEC LR11 1 ;;
    LD.MULT R0 LR10 {{cr.in0}} ; B channel ;;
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
    {% endif %}
    {{ store('patch') }}
    BNE LR13 CR0 output_block ;;
    INC LR4 {{stride}} ;;
    BGE.S LR4 {{cr.limits}}.H output_next_y ;;
    {% if pack > 1 %}
    INC LR15 {{stride * cin}} ;;
    BLT.S LR15 {{cr.lanes}}.L output_x ;;
    SUB LR15 LR15 {{cr.lanes}}.L ; INC LR6 1 ; B output_x ;;
    {% else %}
    INC LR6 {{stride * chunks if stride * chunks < 256 else 255}} ;;
    {% if stride * chunks >= 256 %}INC LR6 {{stride * chunks - 255}} ;;{% endif %}
    B output_x ;;
    {% endif %}
output_next_y:
    INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.ystep}} ;;
    BLT.S LR3 {{cr.limits}}.L output_y ;;
    HALT ;;
{% if padding %}
skip_x:
    ADD LR1 LR1 {{cr.tap}}.L ; {% if chunks > 1 %}INC LR10 {{chunks - 1}} ;{% endif %} B next_x ;;
skip_y:
    {% if 2 * cin * kw >= 32768 %}
    {% for i in range(kw) %}ADD LR1 LR1 {{cr.tap}}.L ;;{% endfor %}
    B next_y ;;
    {% else %}
    ADD LR1 LR1 {{cr.tap}}.H ; B next_y ;;
    {% endif %}
{% endif %}
