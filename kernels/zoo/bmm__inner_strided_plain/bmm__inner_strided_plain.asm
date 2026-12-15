    SET LR1 CR0 ; SET LR2 {{ cr.nrows }} ;;
nloop:
    SET LR9 LR1 ;;
{% for bb in range(b) %}
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR8 {{ bb // 2 }} ; INC LR11 {{ (bb % 2) * 64 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR10 ; SET LR12 CR0 ;;
    INC LR12 {{ bb }} ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    ADD LR9 LR9 {{ cr.batchb }} ;;
    MULT.RC.VV LR11 R0 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.full }}.L ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tiles }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR2 1 ;;
    BGT.S LR2 CR0 nloop ;;
    HALT ;;
