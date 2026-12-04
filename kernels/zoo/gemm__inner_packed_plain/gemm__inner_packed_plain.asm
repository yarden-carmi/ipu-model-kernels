{# Two separately scaled digits per weight block; both use the same input row. #}
{% set spatial = in0_d2 * in0_d3 %}
{% set middle = k >= 256 and spatial > 1024 %}
{% set fix = 22 if spatial <= 256 else (24 if k >= 256 else (26 if k >= 128 else 32)) %}
{% set partial = in0_d2 % (128 // in0_d3) != 0 %}
{% macro mac(lane, first=false) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro block(count, final=false) %}
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ; SET LR1 CR0 ; SET LR2 {{ cr.width }} ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.w }} ; DEC LR1 1 ; DEC LR2 1 ;;
{% for j in range(count) %}
{% set dual = (j < 12 or j >= 18) if middle else j < fix %}
{% set advance = not final or not loop.last %}
    {{ mac('LR1') }} ; INC LR1 1 {% if not dual %}; INC LR2 1 {% if advance %}; ADD LR6 LR6 {{ cr.tiles }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %}{% endif %} ;;
{% if dual %}
    {{ mac('LR2') }} ; INC LR2 1 {% if advance %}; ADD LR6 LR6 {{ cr.tiles }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %}{% if not final and loop.last %} ; DEC LR14 1 ; BNE LR14 CR1 block_loop{% endif %} ;;
{% endif %}
{% endfor %}
{% if not final and not middle and fix < 32 %}
    DEC LR14 1 ; BNE LR14 CR1 block_loop ;;
{% endif %}
{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 {{ cr.in0_d0 }} ;;
    SET LR11 CR0 ;;
batch:
    SET LR8 {{ cr.n }} ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
feature:
    SET LR10 LR11 ; SET LR13 {{ cr.tiles }} ;;
pixel:
    SET LR7 LR9 ; SET LR6 LR10 ; SET LR14 {{ cr.prefix_blocks }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    {{ mac('CR1', true) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% if k > 32 %}
block_loop:
    {{ block(32) }}
{% endif %}
    {{ block((k - 1) % 32 + 1, true) }}
{% if partial %}
    BEQ LR13 CR1 tail_store ;;
{% endif %}
    {{ store(cr.full) }} ;;
    INC LR5 1 ; INC LR10 1 ; DEC LR13 1 ; BNE LR13 CR1 pixel ;;
{% if partial %}
    B next_feature ;;
tail_store:
    {{ store(cr.tail) }} ;;
    INC LR5 1 ;;
next_feature:
{% endif %}
    SET LR9 LR7 ; DEC LR8 1 ; BNE LR8 CR1 feature ;;
    ADD LR11 LR11 {{ cr.batchstride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
