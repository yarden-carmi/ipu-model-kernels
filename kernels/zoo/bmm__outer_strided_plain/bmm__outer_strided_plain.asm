{# Stream one RHS feature row for each interleaved query feature. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR14 CR0 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 LR0 ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR7 LR1 ;;
tile:
{% if in0_d4 == 2 and in0_d3 <= 128 and k == in0_d3 * 2 %}
    SET LR9 LR7 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR8 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR13 128 ; INC LR8 1 ; LD.MULT R1 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.ntiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    SET LR10 {{ cr.k }} ; SET LR8 CR1 ;;
    DEC LR10 2 ; INC LR8 1 ;;
    BEQ LR10 CR0 fast_last ;;
fast_loop:
{% if k >= 4 and k <= 64 and k % 2 == 0 %}
{% for i in range(k // 2 - 1) %}
    MULT.RC.VE LR14 LR13 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.ntiles }} ; INC LR12 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.ntiles }} ; INC LR13 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
{% endfor %}
{% else %}
    MULT.RC.VE LR14 LR13 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.ntiles }} ; INC LR12 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.ntiles }} ; INC LR13 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; DEC LR10 2 ; BNE LR10 LR8 fast_loop ;;
{% endif %}
fast_last:
    MULT.RC.VE LR14 LR13 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
{% else %}
    SET LR8 LR5 ; SET LR9 LR7 ; SET LR10 {{ cr.k }} ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ; BEQ LR10 CR1 store ;;
next:
    ADD LR8 LR8 {{ cr.achunks }}.L ; ADD LR9 LR9 {{ cr.ntiles }} ; INC LR11 1 ;;
    BNE LR11 {{ cr.achunks }}.H load ;;
    SET LR11 CR0 ; INC LR12 1 ; ADD LR8 LR5 LR13 ;;
    BLT.S LR12 {{ cr.lanes }} load ;;
    SET LR12 CR0 ; INC LR13 1 ; ADD LR8 LR8 LR13 ;;
load:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; BNE LR10 CR1 next ;;
{% endif %}
store:
    BEQ LR6 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; INC LR7 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    ADD LR5 LR5 {{ lr.arow }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
