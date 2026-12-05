{% set pack = 128 // out0_d0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    ADD LR11 LR10 LR10 ;;
nloop:
    LD.MULT R1 LR1 {{ cr.w }} ; SET LR6 CR0 ; SET LR8 CR0 ;;
group:
    MULT.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR9 CR0 ; SET LR3 CR0 ;;
    ADD LR5 LR1 CR1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR10 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR11 ;;
pair:
{% for b in range(out0_d0) %}
    SET LR4 LR6 ;;
{% for x in range(b) %}    INC LR4 {{ in0_d1 * ((in0_d2 + 1) // 2) }} ;;
{% endfor %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ;;
    INC LR3 1 ;;
{% endfor %}
    INC LR6 2 ; INC LR9 1 ; BLT.S LR9 {{ cr.pairs }} pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} group ;;
    INC LR1 3 ; INC LR2 1 ; BLT.S LR2 {{ cr.last_n }} nloop ;;
    HALT ;;
