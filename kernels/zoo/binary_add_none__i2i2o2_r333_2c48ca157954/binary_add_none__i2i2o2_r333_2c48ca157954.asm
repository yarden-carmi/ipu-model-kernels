// Gather the transposed view directly into the accumulator.
{% macro scatter(lane) %}
    MULT.EE {{ lane }} CR1 0 LR13 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar_and_empty }}.L
{% endmacro %}

    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ; SET LR0 CR0 ; SET LR14 CR0 ;;
    INC LR0 126 ; INC LR14 128 ; SET LR3 {{ cr.step_rows }} ;;
    SUB LR4 LR14 {{ cr.step_lane }} ; INC LR3 1 ;;
row:
    SET LR10 LR8 ; SET LR11 CR0 ;;
block:
    SET LR1 LR7 ; SET LR2 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    ADD LR5 LR10 {{ cr.step_rows }} ; ADD LR6 LR10 LR3 ; DEC LR2 1 ;;
gather:
    // LR5 and LR6 are the next source row without and with a lane wrap.
    {{ scatter('LR12') }} ; SET LR12 LR1 ; INC.MODP2 LR1 {{ cr.step_lane }} 7 ; INC LR2 1 ; BGE.S LR1 LR4 carry ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR12 LR5 ; ADD LR6 LR5 LR3 ; ADD LR5 LR5 {{ cr.step_rows }} ; BLT.S LR2 LR0 gather ;;
last:
    // Peel lane 127: do not prefetch past the last valid element.
    {{ scatter('LR1') }} ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.out0_d1 }} ; INC LR11 1 ; INC LR2 1 ;;
    MULT.VE LR13 CR1 0 LR13 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; SET LR12 LR9 ; INC LR9 1 ; BLT.S LR11 {{ cr.blocks }} block ;;
    INC LR7 1 ; BEQ LR9 {{ cr.rows }} row_done ;;
    BLT.S LR7 LR14 row ;;
    SET LR7 CR0 ; INC LR8 1 ; B row ;;
row_done:
    BEQ LR9 {{ cr.packed_rows }} finish ;;
pad:
    MULT.VE LR13 CR0 0 LR13 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar_and_empty }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.packed_rows }} pad ;;
finish:
    HALT ;;
carry:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR12 LR6 ; ADD LR5 LR6 {{ cr.step_rows }} ; ADD LR6 LR6 LR3 ; BLT.S LR2 LR0 gather ;;
    B last ;;
