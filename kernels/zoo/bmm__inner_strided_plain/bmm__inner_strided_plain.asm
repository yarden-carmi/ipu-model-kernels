    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.s0_b }} ;;
head:
    SET LR6 {{ cr.s0_m }} ; SET LR7 LR1 ;;
row:
    SET LR8 LR2 ; SET LR9 LR3 ; SET LR10 LR7 ; LD.MULT.CYCLIC LR4 {{ cr.bias }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_bias }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.in0 }} ; SET LR11 {{ cr.s0_k }} ;;
{% if s0_k > 1 and 128 % s0_k == 0 %}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; DEC LR11 2 ; DEC LR9 1 ;;
fast_k:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 1 ; INC LR9 1 ; DEC LR11 1 ; BGT.S LR11 CR0 fast_k ;;
    INC LR9 1 ;;
{% else %}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
kloop:
    BEQ LR11 CR1 klast ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 1 ; DEC LR11 1 ;;
    INC.MODP2 LR9 CR1 7 ;;
    BNE LR9 CR0 kloop ;;
    INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; B kloop ;;
{% endif %}
klast:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; DEC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 {{ cr.arows }} ; BNE LR6 CR0 nextrow ;;
    INC LR4 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 done ;;
    ADD LR2 LR2 {{ cr.kstride }} ; INC.MODP2 LR9 CR1 7 ;;
    SET LR3 LR9 ; BNE LR9 CR0 head ;;
    INC LR1 1 ; B head ;;
nextrow:
    INC LR4 1 ; B row ;;
done:
    HALT ;;
