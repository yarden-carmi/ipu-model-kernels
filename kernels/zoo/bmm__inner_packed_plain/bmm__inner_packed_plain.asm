{# Stream pairs of RHS rows packed into one 128-lane row. #}
{% macro product(first, index) %}
    MULT.RC.VE {{ index }} LR10 0 LR14 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC.MODP2 LR10 CR1 7 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
head:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR13 CR0 ;;
row:
    SET LR9 LR2 ; SET LR10 LR3 ; SET LR11 LR6 ;;
    DEC LR10 1 ;;
    SET LR8 {{ cr.pair_count }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ;;
    {{ product(true, 'LR14') }}
    SET LR12 CR0 ;;
    INC LR12 64 ;;
    {{ product(false, 'LR12') }}
    DEC LR8 1 ; BEQ LR8 CR1 store ;;
next_pair:
    INC LR11 1 ; SET LR12 LR15 ;;
    DEC LR12 1 ;;
    BNE LR10 LR12 no_reload ;;
    SET LR10 LR12 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
no_reload:
    SET LR12 CR0 ;;
    INC LR12 64 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ;;
    {{ product(false, 'LR14') }}
    {{ product(false, 'LR12') }}
    DEC LR8 1 ; BNE LR8 CR1 next_pair ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ;;
    INC LR7 1 ;;
    BEQ LR4 {{ cr.m }} end_head ;;
{% if k % 128 == 0 %}
    ADD LR2 LR2 {{ cr.astep }} ; INC LR13 1 ;;
{% else %}
    INC LR3 64 ; INC LR13 1 ;;
    BLT.S LR3 LR15 slot_ready ;;
    DEC LR3 128 ; INC LR2 1 ;;
slot_ready:
{% endif %}
    SET LR8 CR0 ;;
    INC LR8 9 ;;
    BNE LR13 LR8 row ;;
    SET LR13 CR0 ; INC LR2 4 ;;
{% if k % 128 != 0 %}
    BEQ LR3 CR0 row ;;
    SET LR3 CR0 ; INC LR2 1 ;;
{% endif %}
    B row ;;
end_head:
    ADD LR1 LR1 {{ cr.ahead }} ; ADD LR6 LR6 {{ cr.bhead_new }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.b }} head ;;
    HALT ;;
