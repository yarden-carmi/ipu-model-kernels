{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro prod(c, a) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ a }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ prod('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ prod(cr.fp_top_identity, 'ADD.FIRST') }}
    {{ prod(cr.fp_base_identity, 'SUB') }}
    {{ prod(cr.nx_identity, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.out0 }} LR14 ;;
    SET LR3 CR0 ; SET LR0 CR0 ; SET LR9 CR0 ;;
batch_loop:
    SET LR1 CR0 ; SET LR11 CR0 ; SET LR10 LR0 ;;
width_loop:
    SET LR2 CR0 ; SET LR7 LR10 ;;
channel_loop:
    SET LR4 LR7 ; SET LR8 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
tile_loop:
    SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR8 1 ;;
    BEQ LR8 {{ cr.height }} tile_done ;;
    BLT.S LR8 LR15 gather_loop ;; B tile_done ;;
gather_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR8 1 ;;
    BEQ LR8 {{ cr.height }} tile_done ;;
    BLT.S LR8 LR15 gather_loop ;;
tile_done:
    BEQ LR8 {{ cr.height }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR15 128 ; B tile_loop ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR8 {{ cr.height }} tile_loop ;;
    ADD LR7 LR7 {{ cr.plane }} ; INC LR2 1 ;; BLT.S LR2 {{ cr.channels }} channel_loop ;;
    INC LR1 1 ; INC.MODP2 LR11 CR1 7 ;; BNE LR11 CR0 width_same ;;
    INC LR10 1 ;;
width_same:
    BLT.S LR1 {{ cr.width }} width_loop ;;
    SET LR2 CR0 ;;
batch_step:
    ADD LR0 LR0 {{ cr.plane }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} batch_step ;;
    INC LR9 1 ;; BLT.S LR9 LR5 batch_loop ;;
    HALT ;;
