{% set full = cr.ds_trans ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro prod(c, a) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ a }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ prod('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    BEQ {{ cr.qf_in0 }}.L LR8 scalar_ready ;;
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ prod(cr.fp_top, 'ADD.FIRST') }}
    {{ prod(cr.fp_base, 'SUB') }}
    {{ prod(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
scalar_ready:
    LD.MULT.CYCLIC LR14 {{ cr.out0 }} LR14 ;;
batch_loop:
    SET LR1 LR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
width_loop:
    SET LR5 LR1 ; SET LR6 CR0 ;;
channel_loop:
    SET LR4 LR5 ; SET LR7 CR0 ;;
{% macro tile(n) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; INC LR7 1 ;;
    BNE LR7 LR9 gather_start_{{ n }} ;;
    SET LR8 LR10 ;;
gather_start_{{ n }}:
    SET LR15 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR8 CR1 single_{{ n }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR15 2 ;;
    BLT.S LR8 LR15 last_{{ n }} ;;
gather_loop_{{ n }}:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR15 1 ; BLT.S LR15 LR8 gather_loop_{{ n }} ;;
last_{{ n }}:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ; B gathered_{{ n }} ;;
single_{{ n }}:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ;;
gathered_{{ n }}:
    ADD LR4 LR4 {{ cr.ic }} ; BEQ LR7 LR9 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
tile_loop:
    {% for n in range(2) %}{{ tile(n) }}{% endfor %}
    B tile_loop ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_trans }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR5 LR5 {{ cr.plane }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel_loop ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR1 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.width }} width_loop ;;
    SET LR0 LR5 ; BLT.S LR5 {{ cr.total_rows }} batch_loop ;;
    HALT ;;
