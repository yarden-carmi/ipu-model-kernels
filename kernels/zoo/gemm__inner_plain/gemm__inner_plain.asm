{# One output row per (batch, n, half of m): lanes = m (128 of them). Each MULT word multiplies one in0 row
   (m, chunk c) by the weight row (n, c) and AGG.SUM reduces its 128 k-lanes into R_ACC lane m. #}
{% macro half(name, sds, endc) %}
    LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR11 CR0 ;;
{{ name }}_c:
    ADD LR12 LR7 LR11 ; ADD LR4 LR10 LR11 ;;
    LD.MULT R0 LR12 {{ cr.w }} ; SUB LR4 LR4 {{ cr.chunks }} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR9 127 ;;
{{ name }}_m:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR9 1 ; BNE LR9 {{ endc }} {{ name }}_m ;;
    INC LR11 1 ;;
    BNE LR11 {{ cr.chunks }} {{ name }}_c ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ sds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR10 LR10 LR14 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR1 {{ cr.out0_d0 }} ;;
    SET LR13 {{ cr.onesrow }} ;;
b_loop:
    SET LR7 {{ cr.out0_d2 }} ; SET LR2 CR0 ;;
n_loop:
    SET LR10 LR6 ; SET LR8 {{ cr.hfull }} ;;
    BEQ LR8 CR0 last_half ;;
h_loop:
    {{ half('full', cr.full, cr.endfull) }}
    DEC LR8 1 ;;
    BNE LR8 CR0 h_loop ;;
last_half:
    {{ half('last', cr.tail, cr.endtail) }}
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR2 1 ;;
    BNE LR2 {{ cr.out0_d2 }} n_loop ;;
    ADD LR6 LR6 LR15 ; DEC LR1 1 ;;
    BNE LR1 CR0 b_loop ;;
    HALT ;;
