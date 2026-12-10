{# First draft: K-lane dot products gathered into the output's M lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR3 1 ;;
channel:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR13 LR10 ;;
tile:
    SET LR7 CR0 ;;
row:
    SET LR8 LR2 ; SET LR9 LR4 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.w }} ;;
{% for j in range((s0_k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{ (cr.lastk if loop.last else cr.full) }}.L{% if not loop.last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0{% endif %} ;;
{% if not loop.last %}
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.w }} ;;
{% endif %}
{% endfor %}
    LD.MULT R0 LR10 {{ cr.bias }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.lastk }}.H ;;
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.lastk }}.H ;;
    LD.MULT R0 LR13 {{ cr.c }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.lastk }}.H ; INC LR13 {{ (s0_n + 127) // 128 }} ;;
    ADD LR2 LR2 {{ cr.chunks }} ; INC LR7 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.s0_m }} check_tile ;;
    B store_tile ;;
check_tile:
    BLT.S LR7 LR14 row ;;
store_tile:
{% if s0_m > 128 %}
    BEQ LR6 {{ cr.s0_m }} tail_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    B stored ;;
tail_store:
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% if s0_m > 128 %}
stored:
{% endif %}
    INC LR5 1 ; BLT.S LR6 {{ cr.s0_m }} tile ;;
    SET LR2 CR0 ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR1 1 ;;
    INC LR11 1 ;;
    BLT.S LR11 LR14 no_wrap ;;
    SET LR11 CR0 ; INC LR10 1 ;;
no_wrap:
    BLT.S LR1 LR15 channel ;;
    HALT ;;
