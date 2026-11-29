{# R0 is the current column, R1 its horizontal neighbour. #}
{% macro pixel() %}
LD.MULT R0 LR3 {{ cr.in0 }} ;;
MULT.EE LR5 {{ cr.center }} 0 LR0 {{ cr.ds_one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_one }}.L ; LD.MULT R1 LR4 {{ cr.in0 }} ;;
MULT.EE LR6 {{ cr.side }} 0 LR0 {{ cr.ds_one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_one }}.L ;;
MULT.EE LR13 {{ cr.side }} 0 LR0 {{ cr.ds_one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_one }}.L ;;
MULT.EE LR14 {{ cr.corner }} 0 LR0 {{ cr.ds_one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds_one }}.L ;;
INC LR7 1 ;;
{% endmacro %}

{% macro row(phase) %}
SET LR6 LR5 ;;
BEQ LR10 {{ 'CR0' if phase == 'even' else cr.last_y }} y_clamp_{{ phase }} ;;
{{ 'DEC' if phase == 'even' else 'INC' }} LR6 1 ;;
y_clamp_{{ phase }}:
SET LR13 LR5 ; SET LR14 LR6 ;;
INC LR13 128 ; INC LR14 128 ;;
SET LR3 LR1 ; SET LR9 CR0 ; SET LR7 CR0 ;;
MULT.EE LR0 CR0 0 LR0 {{ cr.ds_one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
x_loop_{{ phase }}:
SET LR4 LR3 ;;
BEQ LR9 CR0 left_{{ phase }} ;;
SUB LR4 LR3 {{ cr.channels }} ;;
left_{{ phase }}:
{{ pixel() }}
SET LR4 LR3 ;;
BEQ LR9 {{ cr.last_x }} right_{{ phase }} ;;
ADD LR4 LR3 {{ cr.channels }} ;;
right_{{ phase }}:
{{ pixel() }}
ADD LR3 LR3 {{ cr.channels }} ; INC LR9 1 ; BLT.S LR9 {{ cr.last_x }} x_loop_{{ phase }} ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
INC LR8 1 ;;
{% endmacro %}

channel_loop:
SET LR5 CR0 ; SET LR10 CR0 ;;
y_loop:
{{ row('even') }}
{{ row('odd') }}
INC LR5 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.last_y }} y_loop ;;
INC LR1 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.last_channel }} channel_loop ;;
HALT ;;
