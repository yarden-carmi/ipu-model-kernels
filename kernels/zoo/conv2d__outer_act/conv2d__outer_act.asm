{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{# The window at lane 64 joins the rotated first tap and the native second tap. #}
{% macro loadtap(tap, slot, base) %}
{% set dy, dx = tap %}
    {{ ['SUB','SET','ADD'][dx+1] }} LR6 {{ ['LR4','LR3','LR5'][dy+1] }}{{ ' CR1' if dx else '' }} ; LD.MULT.CYCLIC LR6 {{ base }} {{ slot }}
{% endmacro %}
{% macro pair(tag, taps, first) %}
    {{ loadtap(taps[0], 'LR0', cr.staged) }} ; SET LR8 LR15 ;;
{% if taps | length == 2 %}
    {{ loadtap(taps[1], 'LR11', cr.in0) }} ;;
{% endif %}
    LD.MULT R0 LR7 {{ cr.weights }} ;;
dot_{{ tag }}:
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ qi }} ; {{ 'AGG.SUM.FIRST' if first else 'AGG.SUM' }} LR8 {{ ds }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.last_dot }} dot_{{ tag }} ;;
{% endmacro %}
{% macro pixel(y, x) %}
{% set tag = (y+1) ~ '_' ~ (x+1) %}
{% set starts = ['CR0', 'LR9', 'LR10', 'LR13', 'LR14', cr.full ~ '.H', cr.tail ~ '.H', cr.offsets ~ '.L', cr.offsets ~ '.H'] %}
{% set taps = [] %}
{% for dy in [-1,0,1] if not y or dy != y %}
{% for dx in [-1,0,1] if not x or dx != x %}
{% set unused = taps.append((dy,dx)) %}
{% endfor %}
{% endfor %}
pixel_{{ tag }}:
    SET LR7 {{ starts[(y+1)*3+x+1] }} ;;
{% for i in range(0,taps|length,2) %}
    {{ pair(tag ~ '_' ~ i, taps[i:i+2], i == 0) }}
{% endfor %}
    B affine ;;
{% endmacro %}
{% macro dispatch(y) %}
    BEQ LR2 CR0 pixel_{{ y+1 }}_0 ;;
    BEQ LR2 {{ cr.last_x }}.L pixel_{{ y+1 }}_2 ;;
    {{ pixel(y,0) }}
    {{ pixel(y,-1) }}
    {{ pixel(y,1) }}
{% endmacro %}
    INC LR11 128 ; INC LR12 64 ; DEC LR15 1 ;;
    DEC LR4 1 ; SET LR5 {{ cr.last_row }} ;;
    DEC LR5 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ;;
{# Only the first operand needs rotation; second taps load directly from in0. #}
rotate:
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.staged }} LR4 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; BLT.S LR3 LR5 rotate ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.staged }} LR4 ; SET LR3 CR0 ;;
row:
    SET LR2 CR0 ;;
col:
    SUB LR4 LR3 {{ cr.width }} ; ADD LR5 LR3 {{ cr.width }} ; BEQ LR1 CR0 top ;;
    BEQ LR1 {{ cr.last_y }} bottom ;;
    {{ dispatch(0) }}
top:
    {{ dispatch(-1) }}
bottom:
    {{ dispatch(1) }}
affine:
{# Preserve a residual when moving the dot products back to the multiplier. #}
    SET LR6 {{ cr.last_row }} ; SET LR7 {{ cr.last_x }}.H ;;
    INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.staged }} LR6 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR11 ;;
    LD.MULT R0 LR6 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.staged }} LR6 ;;
    LD.MULT R1 LR6 {{ cr.staged }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR11 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR11 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR11 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.last_x }}.L col ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last_y }} row ;;
    HALT ;;
