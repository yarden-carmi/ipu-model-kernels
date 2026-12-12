{# Outer product as in the seed, with columns on the vector lanes and
   the query scalar selected from the producer's head lanes. #}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for digit in (value | string) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    SET LR15 {{ reg }} ; ADD {{ reg }} {{ reg }} {{ reg }} ;;
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    ADD {{ reg }} {{ reg }} LR15 ;;
    INC {{ reg }} {{ digit }} ;;
    {% endfor %}
{% endmacro %}
{% set start_col = in1_d2 - in0_d1*n %}
{% set pitch = (in1_d2+127)//128 %}
{% set direct = n <= 128 and n % 16 == 0 and 128 % n == 0 and start_col % n == 0 %}
{% if not direct %}
{# Align each RHS view tile once; all query rows reuse it. #}
    {{ num('LR2', start_col//128) }}
    SET LR0 CR0 ; SET LR12 CR0 ;;
rhs_group:
    SET LR4 {{ cr.in0_d1 }} ; SET LR9 CR0 ;;
    INC LR9 {{ start_col%128 }} ;;
rhs_head:
    SET LR7 LR2 ; SET LR5 {{ cr.k }} ;;
rhs_k:
    SET LR8 LR7 ; SET LR6 {{ cr.brows }} ;;
rhs_tile:
    SET LR11 CR0 ;;
    INC LR11 128 ; BNE LR6 CR1 rhs_tile_init ;;
    SET LR11 CR0 ;;
    INC LR11 {{ (n-1)%128+1 }} ;;
rhs_tile_init:
    SET LR10 LR9 ; SET LR14 CR0 ; SET LR15 CR0 ;;
rhs_load:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR12 ; SET LR13 CR0 ;;
    ADDB LRD12 LR10 ;;
rhs_gather:
    MULT.RC.VE LR12 CR1 0 LR12 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; SET LR12 CR0 ; DEC LR11 1 ; INC.MODP2 LR10 CR1 7 ; BEQ LR11 CR1 rhs_store ;;
    ADDBI LRD14 1 ; ADDBI LRD12 1 ; BNE LR10 CR0 rhs_gather ;;
    SET LR12 CR0 ; INC LR8 1 ; B rhs_load ;;
rhs_store:
    SET LR12 CR0 ; DEC LR6 1 ; BEQ LR6 CR1 rhs_last_tile ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.rhs }} LR0 ;;
    INC LR0 1 ; BNE LR9 CR0 rhs_tile ;;
    INC LR8 1 ; B rhs_tile ;;
rhs_last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in1 }}.L {{ cr.rhs }} LR0 ;;
    INC LR0 1 ; ADD LR7 LR7 LR1 ; DEC LR5 1 ; BNE LR5 CR1 rhs_k ;;
    {{ num('LR8', n) }}
    ADD LR9 LR9 LR8 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
rhs_head_normalize:
    BLT.S LR9 LR8 rhs_head_next ;;
    DEC LR9 128 ; INC LR2 1 ; B rhs_head_normalize ;;
rhs_head_next:
    DEC LR4 1 ; BNE LR4 CR1 rhs_head ;;
    BEQ LR0 LR3 compute ;;
    {{ num('LR8', in1_d1*pitch + start_col//128 - in1_d2//128) }}
    ADD LR2 LR2 LR8 ; B rhs_group ;;
compute:
{% endif %}
    {{ num('LR12', in0_d0) }}
    {{ num('LR14', in0_d2*in0_d3*((in0_d1+127)//128)) }}
{% macro mac(first) -%}
    MULT.RC.VE {{ 'LR11' if direct else 'LR0' }} LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ;;
    DEC LR3 1 ;;
{% if direct %}
    {{ num('LR2', start_col//128) }}
    {{ num('LR9', pitch) }}
{% endif %}
group:
    SET LR4 {{ cr.in0_d1 }} ; SET LR10 CR0 ; SET LR1 LR13 ;;
{% if direct %}
    SET LR11 CR0 ;;
    INC LR11 {{ start_col%128 }} ;;
{% endif %}
head:
    SET LR5 {{ cr.m }} ; SET LR6 LR1 ;;
row:
{% if not direct %}
    SET LR11 LR2 ; SET LR9 {{ cr.brows }} ;;
tile:
{% endif %}
    SET LR7 LR6 ; SET LR8 {{ 'LR2' if direct else 'LR11' }} ; SET LR15 {{ cr.k }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 if direct else cr.rhs }} LR0 ; DEC LR15 1 ; BEQ LR15 CR1 single ;;
    {{ mac(true) }} LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.arows }} ;;
loop:
    LD.MULT.CYCLIC LR8 {{ cr.in1 if direct else cr.rhs }} LR0 ; ADD LR8 LR8 {{ 'LR9' if direct else cr.brows }} ; DEC LR15 1 ; BEQ LR15 CR1 final_mac ;;
    {{ mac(false) }} LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.arows }} ; B loop ;;
single:
    {{ mac(true) }} ADD LR7 LR7 {{ cr.arows }} ; B finish ;;
final_mac:
    {{ mac(false) }} ADD LR7 LR7 {{ cr.arows }} ;;
finish:
{% if not direct %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR11 1 ; B tile ;;
last_tile:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 LR7 ; DEC LR5 1 ; BNE LR5 CR1 row ;;
{% if direct %}
    SET LR8 CR0 ; INC LR11 {{ n }} ; INC.MODP2 LR10 CR1 7 ;;
    INC LR8 128 ;;
    BNE LR11 LR8 head_advanced ;;
    SET LR11 CR0 ; INC LR2 1 ;;
head_advanced:
    DEC LR4 1 ; BEQ LR4 CR1 last_head ;;
{% else %}
    ADD LR2 LR2 {{ cr.head_b }} ; DEC LR4 1 ; BEQ LR4 CR1 last_head ; INC.MODP2 LR10 CR1 7 ;;
{% endif %}
    BNE LR10 CR0 head ;;
    INC LR1 1 ; B head ;;
last_head:
{% if direct %}
    {{ num('LR8', in1_d1*pitch + start_col//128 - in1_d2//128) }}
    ADD LR2 LR2 LR8 ;;
{% endif %}
    ADD LR13 LR13 LR14 ;;
    DEC LR12 1 ; BNE LR12 CR1 group ;;
    HALT ;;
