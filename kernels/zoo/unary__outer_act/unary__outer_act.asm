    SET LR10 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    DEC LR12 1 ;;
batch:
    SET LR11 CR0 ; SET LR3 LR10 ;;
column:
{% if (in0_d1 + 127) // 128 == 1 %}
    SET LR4 CR0 ; SET LR5 LR3 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if in0_d2 > 1 %}
row_fast:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.row_step }} ; INC LR4 1 ; BLT.S LR4 LR14 row_fast ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ;;
{% else %}
    SET LR4 CR0 ; SET LR5 LR3 ;;
row:
    SET LR1 LR5 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (in0_d1 + 127) // 128 > 1 %}
chunk:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; INC LR1 1 ; INC LR6 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR6 {{ cr.chunk_limit }} chunk ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; ADD LR5 LR5 {{ cr.row_step }} ; INC LR4 1 ; BLT.S LR4 {{ cr.row_limit }} row ;;
{% endif %}
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR11 1 ; BLT.S LR11 {{ cr.column_limit }} column ;;
    ADD LR10 LR10 {{ cr.batch_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batch_limit }} batch ;;
    HALT ;;
