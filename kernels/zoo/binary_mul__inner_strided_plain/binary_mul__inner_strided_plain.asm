    {% if out0_d0 == 1 and out0_d1 == 4 and out0_d2 == 128 and out0_d3 == 64 and in0_d1 == 128 and in0_d2 == 512 %}
    # fast path: rows r outer; in1 row r stays in R0 for the 4 heads; in0 row 4r (heads 0,1) and 4r+1 (heads 2,3)
    # sit in R_CYCLIC slots 0 and 128; head h reads lanes 64*(h%2) of its slot.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; INC LR12 128 ; INC LR11 127 ;;
    INC LR13 64 ; INC LR14 192 ; ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR12 ; INC LR10 {{ out0_d2 - 2 }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    INC LR11 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    SET LR2 LR11 ;;
fast_row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SUB LR2 LR2 LR11 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 128 ; INC LR5 3 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 128 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 128 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ; DEC LR10 1 ; BNE LR10 CR0 fast_row ;;
    # last row (r = out0_d2 - 1): no loads past the tensors
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SUB LR2 LR2 LR11 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 128 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 128 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 128 ;;
    HALT ;;
    {% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% if out0_d1 == 2 and out0_d3 == 64 %}
    INC LR1 2 ;
    {% endif %}
    SET LR3 CR0 ; SUB LR2 LR2 CR1 ;;
batch:
    SET LR4 CR0 ; SET LR9 LR1 ;;
head:
    SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 LR4 ;;
    {% if out0_d3 == 64 %}
    SET LR8 LR4 ;; INC.MODP2 LR8 CR0 1 ;;
    ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;;
    {% else %}
    SET LR8 CR0 ;;
    {% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    {% if out0_d2 > 1 %}
row:
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR6 1 ; ADD LR5 LR5 {{ cr.chunks }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR6 {{ cr.penultimate }} row ;;
    {% endif %}
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    INC LR4 1 ;
    {% if out0_d3 == 64 %}
    INC.MODP2 LR7 CR0 1 ;; BEQ LR7 CR0 next_head ;; INC LR1 1 ;;
    {% else %}
    INC LR1 1 ;;
    {% endif %}
next_head:
    BLT.S LR4 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR9 {{ cr.batch_stride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d0 }} batch ;;
    HALT ;;
    {% endif %}
