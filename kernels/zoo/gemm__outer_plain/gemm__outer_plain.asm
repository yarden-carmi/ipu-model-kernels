{% macro tile(ds, loop_label, repeat) %}
{{ loop_label }}:
    SET LR3 LR5 ; SET LR4 CR0 ;;
    LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR10 {{ cr.w }} ; INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR10 3 ;;
{% for j in range(k) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 {{ 128 if loop.first else 129 }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR4 128{% if not loop.last %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.tiles }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR5 1{% if repeat %} ; DEC LR6 1 ; BNE LR6 CR1 {{ loop_label }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ;;
    SET LR9 {{ cr.in0_d0 }} ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.n }} ;;
    DEC LR10 1 ;;
feature:
    SET LR5 LR8 ; SET LR6 {{ cr.tiles }} ;;
{% if in0_d1 > 128 %}
    DEC LR6 1 ;;
    {{ tile(cr.full, 'full_tile', true) }}
{% endif %}
    {{ tile(cr.tail, 'tail_tile', false) }}
    INC LR10 3 ; DEC LR11 1 ; BNE LR11 CR1 feature ;;
    ADD LR8 LR8 {{ cr.batchstride }} ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
