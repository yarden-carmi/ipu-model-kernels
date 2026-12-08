{# Stream B vectors while broadcasting successive packed A values. #}
{% macro product(first=false) %}
    MULT.RC.VE LR13 LR11 0 LR13 {{ cr.width }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{% endmacro %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR13 CR0 ; DEC LR3 1 ;;
    DEC LR7 1 ;;
batch:
    SET LR6 CR0 ;;
row:
    SUB LR9 LR8 CR1 ; SET LR10 {{ cr.k }} ; SET LR4 CR0 ;;
chunk:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SUB LR11 LR13 CR1 ; SET LR12 LR10 ; INC LR7 1 ; BLT.S LR10 {{ cr.full }} bounded ;;
    SET LR12 {{ cr.full }} ;;
bounded:
    # Branches see the lane counter before its increment; MULT sees it after.
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; INC LR9 1 ; SUB LR10 LR10 LR12 ; DEC LR12 3 ; BNE LR4 CR0 dispatch ;;
    BLT.S LR12 LR11 single ;;
    {{ product(true) }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; INC LR11 1 ; INC LR9 1 ; INC LR4 1 ;;
dispatch:
    BLT.S LR12 LR11 last ;;
reduce:
    {{ product() }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; INC LR11 1 ; INC LR9 1 ; BLT.S LR11 LR12 reduce ;;
last:
    {{ product() }} ; INC LR11 1 ; BLT.S CR0 LR10 chunk ;;
    B store ;;
single:
    {{ product(true) }} ; INC LR11 1 ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row ;;
    ADD LR8 LR8 {{ cr.k }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.b }} batch ;;
    HALT ;;
