{% set mf = cr.full ~ '.L' %}
{% set mt = cr.tail ~ '.L' %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 {{ cr.n1 }} ;;
pair:
    MULT.VE LR0 CR1 0 LR0 {{ mf }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; DEC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mf }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mf }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mt }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mt }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mt }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR1 LR1 {{ cr.step }} ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BNE LR3 CR0 pair ;;
    SUB LR1 LR1 {{ cr.unwrap }} ; SET LR3 {{ cr.n1 }} ; INC LR6 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BNE LR6 {{ cr.n2m1 }} pair ;;
    HALT ;;
