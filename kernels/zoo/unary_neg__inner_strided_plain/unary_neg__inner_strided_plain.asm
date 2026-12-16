    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR6 32 ; INC LR7 32 ; INC LR10 {{ (in0_d2 // 2) // 128 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR11 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR11 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR11 ;;
head_loop:
    SET LR3 CR0 ; SET LR5 LR2 ;;
    ADD LR5 LR5 {{ cr.outstep }} ;;
    DEC LR5 1 ; LD.MULT R0 LR1 {{ cr.in3 }} ;;
copy_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in3 }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; BLT.S LR3 {{ cr.rows }} copy_loop ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ;;
    INC LR5 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR8 {{ cr.lanes32 }} ; SET LR9 {{ cr.lanes32 }} ;;
    ADDBI LRD8 4 ;;
    SET LR8 {{ cr.lanes32 }} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
{% for i in range(4) %}
    MULT.RC.VV LR6 R0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD8 0 ;;
{% if not loop.last %}    ADDBI LRD8 8 ;; {% endif %}
{% endfor %}
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR6 64 ; INC LR7 64 ;;
    ADD LR2 LR2 {{ cr.outstep }} ; INC LR4 1 ;;
    INC LR2 1 ; BLT.S LR4 {{ cr.heads }} head_loop ;;
    HALT ;;
