{% set mask = cr.tail ~ '.L' %}
    SET LR1 {{ cr.minus_one }} ; SET LR6 CR0 ; SET LR4 {{ cr.minus_one }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 128 ; SET LR7 CR0 ;;
d0_head:
    LD.MULT R1 LR7 {{ cr.in1 }} ; SET LR3 CR0 ;;
d1_loop:
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR3 1 ; BLT.S LR3 {{ cr.d1m1 }} d1_loop ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in1 }} ; SET LR3 CR0 ; BLT.S LR7 {{ cr.d3m1 }} d1_loop ;;
    INC LR6 1 ; SET LR7 CR0 ; BLT.S LR6 {{ cr.d0m1 }} d0_head ;;
    HALT ;;
