{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.full }}.L
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{%- endmacro %}
{# Four resident weight chunks; alternate the two input registers. #}
{% macro four_chunks(repeat) %}
{% for slot in ['LR0', 'LR4', 'LR7', 'LR14'] %}
    {{ product(slot, 'R' ~ (loop.index0 % 2)) }}{% if loop.first %} ; INC LR3 1{% endif %}{% if not loop.last or repeat %} ; LD.MULT R{{ loop.index % 2 }} LR2 {{ cr.in1 }} ; INC LR2 1{% endif %}{% if loop.last and repeat %} ; BLT.S LR3 LR6 fast_pixel{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR15 LR13 ; SET LR9 CR0 ; SET LR10 LR12 ;;
    DEC LR5 1 ; SET LR14 CR0 ;;
    INC LR14 4 ;;
    BEQ {{ cr.chunks }} LR14 fast_setup ;;
feature:
    SET LR8 LR1 ; SET LR11 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; SET LR2 LR8 ; SET LR3 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR6 {{ cr.width }} ;;
    BEQ LR11 CR1 last_width ;;
pixels:
    SET LR4 LR9 ; SET LR7 {{ cr.chunks }} ;;
dot:
    INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ;;
    {{ product('LR0', 'R0') }} ; DEC LR7 1 ; BNE LR7 CR1 dot ;;
    INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 pixels ;;
    DEC LR11 1 ; BEQ LR11 CR1 last ;;
    {{ store(cr.full) }} ; SET LR8 LR2 ; B tile ;;
last:
    {{ store(cr.mask) }} ; ADD LR9 LR9 {{ cr.wstride }} ; DEC LR10 1 ; BNE LR10 CR1 feature ;;
    ADD LR1 LR1 {{ cr.batchstride }} ; SET LR9 CR0 ; SET LR10 LR12 ;;
    DEC LR15 1 ; BNE LR15 CR1 feature ;;
    HALT ;;
last_width:
    SET LR6 {{ cr.tail }} ; B pixels ;;

fast_setup:
    SET LR4 {{ cr.width }} ;;
    ADD LR7 LR4 LR4 ;;
    ADD LR14 LR7 LR4 ;;
fast_feature:
    SET LR2 LR1 ; SET LR11 {{ cr.tiles }} ; SET LR6 LR9 ;;
{% for slot in ['LR0', 'LR4', 'LR7', 'LR14'] %}
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} {{ slot }}{% if loop.first %} ; DEC LR2 1{% endif %} ;;
{% endfor %}
fast_tile:
    LD.MULT R0 LR9 {{ cr.w }} ; SET LR3 CR0 ; SET LR6 {{ cr.width }} ; BNE LR11 CR1 fast_init ;;
    SET LR6 {{ cr.tail }} ;;
fast_init:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ; DEC LR6 2 ; DEC LR3 1 ;;
    BEQ LR3 LR6 fast_drain ;;
fast_pixel:
    {{ four_chunks(true) }}
fast_drain:
    {{ four_chunks(false) }}
    DEC LR11 1 ; BEQ LR11 CR1 fast_last ;;
    {{ store(cr.full) }} ; B fast_tile ;;
fast_last:
    {{ store(cr.mask) }} ; ADD LR9 LR9 {{ cr.wstride }} ; DEC LR10 1 ; BNE LR10 CR1 fast_feature ;;
    ADD LR1 LR1 {{ cr.batchstride }} ; SET LR9 CR0 ; SET LR10 LR12 ;;
    DEC LR15 1 ; BNE LR15 CR1 fast_feature ;;
    HALT ;;
