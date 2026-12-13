{# Stream RHS rows in their packed batch order. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 {{ cr.groups }} ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR5 LR12 ; SET LR10 CR0 ; SET LR4 CR0 ;;
row:
    SET LR6 LR1 ; SET LR11 {{ cr.achunks }} ; SET LR7 CR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR13 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; ADD LR6 LR6 {{ cr.bstride }} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    SET LR8 CR0 ;;
    INC LR8 126 ;;
inner:
    MULT.RC.VE LR13 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.bstride }} ; DEC LR8 1 ; BNE LR8 CR1 inner ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR13 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.bstride }} ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
    INC LR5 1 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ; INC LR8 127 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    B inner ;;
store:
{% if m == 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR10 1 ; INC LR5 1 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR4 ; SET LR8 LR4 ; INC LR10 1 ; INC LR5 1 ;;
    INC LR8 2 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR8 ;;
    BNE LR4 CR0 pack ;;
    INC LR4 1 ; B row ;;
pack:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    DEC LR6 1 ; DEC LR7 1 ; INC LR15 63 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    INC LR8 2 ; INC LR9 3 ; INC LR11 63 ;;
pack_lane:
{% for part in range(2) %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.tails }}.H ; INC LR6 1 ; INC LR7 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR7 {{ cr.tails }}.H ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR15 {{ cr.tails }}.H ; INC LR15 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR15 {{ cr.tails }}.H ; {% if part == 1 %}BLT.S LR6 LR11 pack_lane ; {% endif %}LD.MULT R0 LR0 {{ cr.tmp }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR4 CR0 ;;
    BLT.S LR10 {{ cr.m }} row ;;
{% endif %}
    ADD LR12 LR12 {{ cr.ahead }} ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    INC LR14 1 ; BEQ LR13 CR0 second ;;
    SET LR13 CR0 ; INC LR1 1 ;;
    SET LR8 CR0 ;;
    INC LR8 4 ;;
    BLT.S LR14 LR8 batch ;;
    SET LR14 CR0 ; ADD LR1 LR1 {{ cr.bgroup }} ; B batch ;;
second:
    INC LR13 64 ; B batch ;;
done:
    HALT ;;
