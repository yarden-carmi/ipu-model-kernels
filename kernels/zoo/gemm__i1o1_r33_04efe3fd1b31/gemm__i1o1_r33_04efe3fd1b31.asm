{% if m == 32 and k % 512 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR4 CR0 ;;
# Transpose each 128-feature block so the reduction runs across lanes.
transpose_block:
    SET LR3 CR0 ; ADD LR9 LR8 LR11 ;;
transpose_row:
    SET LR1 LR8 ; SUB LR5 LR0 LR13 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% macro scatter() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ADD LR5 LR5 LR13 ; ACC.RESHAPE LRD2 LRD4 7
{% endmacro %}
gather:
    {{ scatter() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 4 ; BLT.S LR1 LR9 gather ;;
    {{ scatter() }} ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR6 ;;
    ADD LR3 LR3 LR13 ;;
    INC LR6 1 ; INC LR7 1 ; BLT.S LR7 LR12 transpose_row ;;
    SET LR7 CR0 ; INC LR8 1 ; INC LR4 1 ; BLT.S LR4 LR2 transpose_block ;;
    SET LR4 CR0 ; ADD LR8 LR8 LR14 ; BLT.S LR1 LR10 transpose_block ;;

    SET LR6 CR0 ; SET LR8 CR0 ;;
    DEC LR6 1 ;;
output_row:
    SET LR1 CR0 ; SET LR7 CR0 ;;
    DEC LR1 1 ;;
{% if bias %}
    LD.MULT R0 LR8 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
feature_block:
    LD.MULT R0 LR6 {{ cr.w }} ; INC LR6 1 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.packed }} LR0 ; INC LR1 1 ;;
{% macro dot(tail) %}
    MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 CR15.L {{ tail }} ;;
{% endmacro %}
{% for i in range(31) %}
    {{ dot('; LD.MULT.CYCLIC LR1 ' ~ cr.packed ~ ' LR0 ; INC LR1 1' ~ (' ; INC LR2 1' if i != 0 else '')) }}
{% endfor %}
    {{ dot('; INC LR2 1 ; INC LR7 1') }}
    BLT.S LR7 {{ cr.K }} feature_block ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; BLT.S LR8 LR15 output_row ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    SET LR7 CR0 ;;
    SET LR9 CR0 ;;
n_loop:
    SET LR2 CR0 ; ADD LR11 LR1 {{ cr.K }} ;;
    DEC LR11 1 ;;
m_loop:
    SET LR3 LR2 ;;
    SET LR4 LR1 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
weight_loop:
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR5 CR0 ; SET LR8 {{ cr.full_pipe_bound }} ; BNE LR4 LR11 preload ;;
    SET LR8 {{ cr.tail_pipe_bound }} ;;
preload:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR5 1 ; DEC LR8 1 ; BLT.S LR8 CR0 last_tap ;;
# The cyclic load feeds the next word; stop prefetching at the row boundary.
{% macro tap() %}
    MULT.RC.VE LR0 LR5 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD
{% endmacro %}
k_loop:
    {{ tap() }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.MB }} ; INC LR5 1 ; BLT.S LR5 LR8 k_loop ;;
last_tap:
    {{ tap() }} ; INC LR5 1 ; ADD LR3 LR3 {{ cr.MB }} ; INC LR4 1 ; BLT.S LR4 LR11 weight_loop ;;
{% if bias %}
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.MB }} full_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    BEQ CR0 CR0 stored ;;
full_store:
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
stored:
    INC LR9 1 ;;
    BLT.S LR2 {{ cr.MB }} m_loop ;;
    ADD LR1 LR1 {{ cr.K }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.n }} n_loop ;;
    HALT ;;
{% endif %}
