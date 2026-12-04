{# LR0/LR7 select the first/second pixel's channel vector in a packed row.
   Stage each pixel in the low half of its scratch row, then pack both. #}
{% macro load(ptr) %}LD.MULT.CYCLIC {{ ptr }} {{ cr.in0 }} LR0{% endmacro %}
{% macro mul(idx, weight) %}MULT.RC.VE {{ idx }} {{ weight }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L{% endmacro %}

{% macro pack() %}
LD.MULT.CYCLIC LR0 {{ cr.pair }} LR0 ;;
MULT.RC.VE LR0 {{ cr.unscale }} 0 LR0 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR12 {{ cr.pair }} LR0 ;;
MULT.RC.VE LR0 {{ cr.unscale }} 0 LR0 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR13 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
INC LR8 1 ;;
{% endmacro %}

{# The four products count the center, horizontal, vertical, and diagonal
   taps of the 4x4 tile with multiplicities 9, 3, 3, and 1. #}
{% macro output(center, side, x, xy, slot) %}
{{ load('LR3') }} ;;
{{ mul(center, cr.center) }} ; ACC.ADD.FIRST ; {{ load(x) }} ;;
{{ mul(side, cr.side) }} ; ACC.ADD ; {{ load('LR4') }} ;;
{{ mul(center, cr.side) }} ; ACC.ADD ; {{ load(xy) }} ;;
{{ mul(side, cr.corner) }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.pair }} {{ slot }} ;;
{% endmacro %}

{% macro row(phase) %}
ADD LR2 LR1 CR0 ;;
BEQ LR10 {{ 'CR0' if phase == 'even' else cr.last_y }} y_clamped_{{ phase }} ;;
{{ 'SUB' if phase == 'even' else 'ADD' }} LR2 LR1 {{ cr.packed_w }} ;;
y_clamped_{{ phase }}:
ADD LR3 LR1 CR0 ; ADD LR4 LR2 CR0 ; SET LR9 CR0 ;;
x_loop_{{ phase }}:
BEQ LR9 CR0 left_clamped_{{ phase }} ;;
ADD LR5 LR3 CR0 ; ADD LR6 LR4 CR0 ;;
DEC LR5 1 ; DEC LR6 1 ;;
{{ output('LR0', 'LR7', 'LR5', 'LR6', 'LR0') }}
BEQ CR0 CR0 left_done_{{ phase }} ;;
left_clamped_{{ phase }}:
{{ output('LR0', 'LR0', 'LR3', 'LR4', 'LR0') }}
left_done_{{ phase }}:
{{ output('LR0', 'LR7', 'LR3', 'LR4', 'LR12') }}
{{ pack() }}
{{ output('LR7', 'LR0', 'LR3', 'LR4', 'LR0') }}
BEQ LR9 {{ cr.last_x }} right_clamped_{{ phase }} ;;
ADD LR5 LR3 CR0 ; ADD LR6 LR4 CR0 ;;
INC LR5 1 ; INC LR6 1 ;;
{{ output('LR7', 'LR0', 'LR5', 'LR6', 'LR12') }}
BEQ CR0 CR0 right_done_{{ phase }} ;;
right_clamped_{{ phase }}:
{{ output('LR7', 'LR7', 'LR3', 'LR4', 'LR12') }}
right_done_{{ phase }}:
{{ pack() }}
INC LR3 1 ; INC LR4 1 ; INC LR9 1 ;;
BLT.S LR9 {{ cr.packed_w }} x_loop_{{ phase }} ;;
{% endmacro %}

INC LR12 1 ; INC LR13 2 ;;
batch_loop:
SET LR10 CR0 ;;
y_loop:
{{ row('even') }}
{{ row('odd') }}
ADD LR1 LR1 {{ cr.packed_w }} ; INC LR10 1 ;;
BLT.S LR10 LR14 y_loop ;;
INC LR11 1 ;;
BLT.S LR11 {{ cr.in0_d0 }} batch_loop ;;
HALT ;;
