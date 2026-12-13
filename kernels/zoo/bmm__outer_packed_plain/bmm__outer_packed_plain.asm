    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.groups }} ;;
group:
    SET LR5 {{ cr.m }} ; SET LR13 CR0 ; SET LR14 CR0 ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR15 CR0 ;;
tile:
    ADD LR7 LR1 LR14 ; SET LR9 LR13 ; ADD LR10 LR2 LR15 ;;
    SET LR8 LR7 ; SET LR11 {{ cr.k }} ; SET LR12 CR0 ;;
    INC LR12 8 ;;
    BLT.S {{ cr.fastflag }} LR12 aligned ;;
    BEQ {{ cr.fastflag }} LR12 fast_first ;;
    SET LR12 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
advance:
    ADD LR10 LR10 {{ cr.ntiles }} ; ADD LR9 LR9 {{ cr.m }} ; INC LR12 1 ;;
    INC LR0 128 ;;
wrap:
    BLT.S LR9 LR0 wrapped ;;
    DEC LR9 128 ; INC LR8 1 ; B wrap ;;
wrapped:
    DEC LR0 128 ;;
    INC LR12 124 ;;
    DEC LR12 128 ;;
    BEQ LR12 CR0 block ;;
    INC LR12 4 ; B load ;;
block:
    ADD LR7 LR7 {{ cr.astride }} ; SET LR9 LR13 ;;
    SET LR8 LR7 ;;
load:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BNE LR11 CR1 advance ;;
    B store ;;
{% macro fastblock(first) %}
    SET LR9 CR0 ; DEC LR11 4 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR9 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and i == 0 else '' }} ; ADD LR10 LR10 {{ cr.ntiles }} ; INC LR9 1 {% if i < 3 %}; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 {% else %}; BNE LR11 CR0 fast_loop {% endif %} ;;
{% endfor %}
{% endmacro %}
fast_first:
    {{ fastblock(true) }}
    B store ;;
fast_loop:
    {{ fastblock(false) }}
    B store ;;
aligned:
    SET LR12 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR8 1 ;;
    BEQ LR11 CR1 aligned_single ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR11 1 ; ADD LR10 LR10 {{ cr.ntiles }} ;;
aligned_loop:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR8 1 ; BEQ LR11 CR1 aligned_last ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR11 1 ; ADD LR10 LR10 {{ cr.ntiles }} ; B aligned_loop ;;
aligned_last:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
aligned_single:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    BEQ LR6 CR1 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; INC LR15 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    INC LR13 1 ; INC LR0 128 ;;
    BLT.S LR13 LR0 row_nowrap ;;
    DEC LR13 128 ; INC LR14 1 ;;
row_nowrap:
    DEC LR0 128 ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR1 LR1 {{ cr.abatch }} ; ADD LR2 LR2 {{ cr.bbatch }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
