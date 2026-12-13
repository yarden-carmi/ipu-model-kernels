{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro save_dot() -%}
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in0 }}.L {{ cr.dot }} LR0 ;
{%- endmacro %}
{% macro scale_store(half, next='') %}
    MULT.RC.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; {{ next }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
batch:
    SET LR4 CR1 ;;
row:
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR5 CR0 ;;
tile:
    ADD LR7 LR2 LR5 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; BEQ {{ cr.last_k }}.L CR0 single ;;
    {{ mac(true) }} ADD LR7 LR7 {{ cr.tiles_bounds }}.L ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; BEQ {{ cr.last_k }}.L CR1 last ;;
reduce:
    {{ mac() }} ADD LR7 LR7 {{ cr.tiles_bounds }}.L ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR6 1 ; BLT.S LR6 {{ cr.last_k }}.H reduce ;;
last:
    {{ mac() }} INC LR6 1 ; {{ save_dot() }} ;;
reload:
    LD.MULT.CYCLIC LR0 {{ cr.dot }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.tiles_bounds }}.H full ;;
    {{ scale_store('H') }}
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.s0_m }} row ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.rhs_batch }} ; BLT.S LR1 {{ cr.s0_b }} batch ;;
    HALT ;;
full:
    {{ scale_store('L', 'B tile') }}
single:
    {{ mac(true) }} {{ save_dot() }} B reload ;;
