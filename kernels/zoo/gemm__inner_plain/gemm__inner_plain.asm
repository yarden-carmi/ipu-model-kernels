{% set full = cr.full_tail ~ '.L' %}
{% set tail = cr.full_tail ~ '.H' if out0_d3 % 128 else full %}
{% set qi = cr.fmt0 ~ '.L' %}
{% set qo = cr.fmt0 ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% macro copy(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; INC LR6 1
{%- endmacro %}
{% macro mac(more) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR3 1{% if more %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR8 gemm_lane{% endif %}
{%- endmacro %}
{% macro append_count(reg) %}
    SET {{ reg }} CR0 ;;
{% set count = out0_d2 - in1_d2 %}
{% for bit in range(count.bit_length()-1, -1, -1) %}
{% if not loop.first %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endif %}
{% if count // 2**bit % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR13 {{ cr.out0_d1 }} ;;
    DEC LR15 1 ;;
    SET LR5 CR0 ; SET LR6 LR15 ;;
copy_plane:
{% if out0_d3 <= 128 %}
    SUB LR1 LR5 {{ cr.out0_d1 }} ;;
    SET LR7 {{ cr.cache_rows }} ; LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR1 LR1 {{ cr.out0_d1 }} ;;
    DEC LR7 1 ; BEQ LR7 CR1 copy_last ;;
copy_rows:
    {{ copy(tail) }} ; LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR1 LR1 {{ cr.out0_d1 }} ; DEC LR7 1 ; BNE LR7 CR1 copy_rows ;;
copy_last:
    {{ copy(tail) }} ;;
{% else %}
    SET LR1 LR5 ; SET LR7 LR14 ;;
    DEC LR1 1 ;;
copy_token:
    SET LR10 {{ cr.tiles }} ;;
copy_tile:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; DEC LR10 1 ; BEQ LR10 CR1 copy_tail ;;
    {{ copy(full) }} ; B copy_tile ;;
copy_tail:
    {{ copy(tail) }} ; ADD LR1 LR1 LR11 ; DEC LR7 1 ; BNE LR7 CR1 copy_token ;;
{% endif %}
    ADD LR6 LR6 {{ cr.append_rows }} ; DEC LR13 1 ; ADD LR5 LR5 {{ cr.tiles }} ; BNE LR13 CR1 copy_plane ;;
    ADD LR5 LR5 LR8 ;;
    SET LR13 {{ cr.out0_d1 }} ; DEC LR12 1 ; BNE LR12 CR1 copy_plane ;;

{# Keep the original K-lane scalar broadcast, with one weight row per tap. #}
    SET LR1 LR15 ; SET LR5 {{ cr.cache_rows }} ; SET LR9 {{ cr.m }} ;;
    DEC LR5 1 ; SET LR14 CR0 ;;
    INC LR14 {{ (k-1)%128 }} ;;
    {{ append_count('LR13') }}
gemm_row:
    SET LR4 LR15 ; SET LR6 LR5 ; SET LR12 {{ cr.out0_d1 }} ;;
gemm_head:
    SET LR10 {{ cr.tiles }} ;;
gemm_tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR1 ; SET LR7 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 {{ (k+127)//128 }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
gemm_chunk:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR3 LR15 ; SET LR8 CR0 ; BEQ LR7 CR1 gemm_final ;;
    INC LR8 125 ; B gemm_lane ;;
gemm_final:
    SET LR8 LR14 ; BLT.S LR14 CR1 gemm_last ;;
    DEC LR8 2 ;;
gemm_lane:
    {{ mac(true) }} ;;
gemm_last:
    {{ mac(false) }} ; DEC LR7 1 ; BEQ LR7 CR1 gemm_store ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; B gemm_chunk ;;
gemm_store:
    DEC LR10 1 ; BEQ LR10 CR1 gemm_head_store ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR6 ; INC LR6 1 ; B gemm_tile ;;
gemm_head_store:
    ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    ADD LR6 LR6 {{ cr.plane_gap }} ; DEC LR12 1 ; BNE LR12 CR1 gemm_head ;;
    SET LR1 LR2 ; ADD LR5 LR5 {{ cr.tiles }} ; DEC LR9 1 ; BEQ LR9 CR1 finished ;;
    DEC LR13 1 ; BNE LR13 CR1 gemm_row ;;
    ADD LR5 LR5 {{ cr.batch_gap }} ;;
    {{ append_count('LR13') }}
    B gemm_row ;;
finished:
    HALT ;;
