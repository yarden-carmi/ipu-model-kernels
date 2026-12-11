{% set full = cr.ds_pair ~ '.H' %}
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
{% if in0_d3 != 256 %}
    BEQ {{ cr.qf_in0 }}.L LR8 scalar_ready ;;
{% endif %}
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ prod(cr.fp_top, 'ADD.FIRST') }}
    {{ prod(cr.fp_base, 'SUB') }}
    {{ prod(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
scalar_ready:
    LD.MULT.CYCLIC LR14 {{ cr.out0 }} LR14 ;;
batch:
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
column:
    SET LR2 LR0 ; SET LR7 CR0 ;;
channel:
    ADD LR4 LR2 LR1 ; SET LR8 CR1 ;;
{% if in0_d2 > 128 %}
full_tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 CR1 ;;
    INC LR5 125 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
full_gather:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; ADDBI LRD12 1 ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BNE LR5 CR1 full_gather ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; ADDBI LRD12 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR8 1 ;;
    INC LR3 1 ;;
    BLT.S LR8 LR9 full_tile ;;
{% endif %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 {{ cr.htail }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR5 CR1 gather_single ;;
    DEC LR5 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR5 CR1 gather_final ;;
    DEC LR5 1 ;;
gather:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; ADDBI LRD12 1 ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BNE LR5 CR1 gather ;;
gather_final:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; ADDBI LRD12 1 ;;
    B gather_store ;;
gather_single:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ;;
gather_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    ADD LR2 LR2 {{ cr.plane }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.channels }} channel ;;
    ADDBI LRD10 1 ; SET LR8 LR6 ; INC LR6 1 ;;
    INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 no_chunk ;;
    INC LR1 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
no_chunk:
    BLT.S LR6 {{ cr.width }} column ;;
    SET LR0 LR2 ;;
    BLT.S LR0 LR15 batch ;;
    HALT ;;
