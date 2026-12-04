{# Copy a row and extend its two edge values into the adjacent lanes. #}
{% macro extend(ptr, offset) %}
LD.MULT.CYCLIC {{ ptr }} {{ cr.in0 }} LR10 ;;
MULT.RC.VE LR10 CR1 0 LR10 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ;;
ADDBI LRD0 63 ; ADDBI LRD2 64 ;;
MULT.RC.VE LR10 CR1 0 LR10 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
ADDBI LRD0 -63 ; ADDBI LRD2 63 ;;
MULT.RC.VE LR10 CR1 0 LR10 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
SET LR13 CR0 ;;
INC LR13 {{ offset }} ;;
ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.scratch }} LR13 ;;
{% endmacro %}

{# Four products have the 9:3:3:1 tap multiplicities. #}
{% macro phase(xidx, xyidx, offset) %}
MULT.RC.VE LR11 {{ cr.center }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
MULT.RC.VE {{ xidx }} {{ cr.side }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
MULT.RC.VE LR12 {{ cr.side }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
MULT.RC.VE {{ xyidx }} {{ cr.corner }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
SET LR13 CR0 ;;
INC LR13 {{ offset }} ;;
ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.scratch }} LR13 ;;
{% endmacro %}

{# Scatter the two 64-element phase rows to alternating output lanes. #}
{% macro scatter(slot, odd) %}
SET LR0 {{ cr.seq_lo }} ; SET LR1 {{ cr.seq_lo }} ;;
ADDBI LRD0 4 ;;
SET LR0 {{ cr.seq_lo }} ;;
ADD LR2 LR0 LR0 ; ADD LR3 LR1 LR1 ;;
{% if odd %}ADDBI LRD2 1 ;;{% endif %}
{% for i in range(8) %}
MULT.RC.VE {{ slot }} {{ cr.unscale }} 0 LR10 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
{% if not loop.last %}ADDBI LRD0 8 ; ADDBI LRD2 16 ;;{% endif %}
{% endfor %}
{% endmacro %}

{% macro row(which) %}
SET LR5 LR4 ;;
BEQ LR7 {{ 'CR0' if which == 'even' else cr.last_y }} clamp_{{ which }} ;;
{{ 'SUB' if which == 'even' else 'ADD' }} LR5 LR4 {{ cr.in0_d1 }} ;;
clamp_{{ which }}:
{{ extend('LR4', 0) }}
{{ extend('LR5', 1) }}
SET LR13 CR0 ;;
LD.MULT.CYCLIC LR13 {{ cr.scratch }} LR10 ;;
LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11 ;;
INC LR13 1 ;;
LD.MULT.CYCLIC LR13 {{ cr.scratch }} LR14 ;;
LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ;;
{# Compute the clamped right edge while the original rows are resident. #}
MULT.RC.VE LR11 {{ cr.center }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
MULT.RC.VE LR11 {{ cr.side }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
MULT.RC.VE LR12 {{ cr.side }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
MULT.RC.VE LR12 {{ cr.corner }} 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
SET LR13 CR0 ;;
ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.scratch }} LR13 ;;
SET LR14 CR0 ; SET LR15 CR0 ;;
INC LR14 127 ; INC LR15 255 ;;
INC LR15 128 ;;
{{ phase('LR14', 'LR15', 2) }}
SET LR14 CR0 ; SET LR15 CR0 ;;
INC LR14 129 ; INC LR15 255 ;;
INC LR15 130 ;;
{{ phase('LR14', 'LR15', 3) }}
SET LR13 CR0 ;;
INC LR13 2 ;;
LD.MULT.CYCLIC LR13 {{ cr.scratch }} LR10 ;;
INC LR13 1 ;;
LD.MULT.CYCLIC LR13 {{ cr.scratch }} LR11 ;;
{{ scatter('LR10', false) }}
{{ scatter('LR11', true) }}
{# Recompute the clamped right edge, then replace output lane 127. #}
SET LR13 CR0 ;;
LD.MULT.CYCLIC LR13 {{ cr.scratch }} LR11 ;;
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ;;
MULT.RC.VE LR11 {{ cr.unscale }} 0 LR10 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
ADDBI LRD0 63 ; ADDBI LRD2 127 ;;
MULT.RC.VE LR11 {{ cr.unscale }} 0 LR10 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
{% if which == 'even' %}
{# At the top-left corner all taps are the same original input. #}
BNE LR7 CR0 not_top_left ;;
LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR10 ;;
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ;;
MULT.RC.VE LR10 CR1 0 LR10 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
not_top_left:
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% endmacro %}

SET LR10 CR0 ; SET LR11 CR0 ;;
INC LR11 128 ;;
SET LR12 CR0 ;;
INC LR12 192 ;; INC LR12 192 ; SET LR14 CR0 ;;
INC LR14 128 ;; INC LR14 128 ;;
batch_loop:
SET LR7 CR0 ;;
y_loop:
SET LR8 CR0 ;;
channel_loop:
{{ row('even') }}
ADD LR6 LR6 {{ cr.in0_d1 }} ;;
{# The preceding row macro uses LR14 for shifted reads; restore slot 256. #}
SET LR14 CR0 ;; INC LR14 128 ;; INC LR14 128 ;;
{{ row('odd') }}
SUB LR6 LR6 {{ cr.in0_d1 }} ; INC LR4 1 ; INC LR8 1 ;;
INC LR6 1 ;;
SET LR14 CR0 ;; INC LR14 128 ;; INC LR14 128 ;;
BLT.S LR8 {{ cr.in0_d1 }} channel_loop ;;
ADD LR6 LR6 {{ cr.in0_d1 }} ; INC LR7 1 ;;
BLE.S LR7 {{ cr.last_y }} y_loop ;;
INC LR9 1 ;;
BLT.S LR9 {{ cr.in0_d0 }} batch_loop ;;
HALT ;;
