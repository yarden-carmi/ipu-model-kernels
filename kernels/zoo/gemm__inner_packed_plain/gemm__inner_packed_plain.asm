{% set pack = 128 // in0_d3 %}
{% set pitch = (in0_d2 + pack - 1) // pack %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% macro block(count, final=false) %}
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ; INC LR2 127 ; DEC LR1 1 ;;
{% for j in range(count) %}
{% set next = not final or not loop.last %}
{% if j < 20 %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR{{2 if j < 20 else 1}} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR{{2 if j < 20 else 1}} 1 {% if next %}; ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %}{% if not final and loop.last %} ; DEC LR14 1 ; BNE LR14 CR1 taps {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR10 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR12 {{ cr.out0_d0 }} ; DEC LR5 1 ;;
batch:
    SET LR9 CR0 ; SET LR8 {{ cr.s0_n }} ;;
feature:
    SET LR10 LR4 ; SET LR13 {{ cr.pitch }} ;;
spatial:
    SET LR6 LR10 ; SET LR7 LR9 ; SET LR14 {{ cr.blocks }} ; LD.MULT R0 LR9 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% if s0_k > 32 %}
taps:
    {{ block(32) }}
{% endif %}
    {{ block((s0_k - 1) % 32 + 1, true) }}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR13 1 ;;
{% if pitch > 1 and in0_d2 % pack %}
    BEQ LR13 CR0 last_row ;;
    {{ store(full) }}
    B spatial ;;
last_row:
    {{ store(tail) }}
{% else %}
    {{ store(tail if pitch == 1 else full) }}
{% if pitch > 1 %}
    BNE LR13 CR0 spatial ;;
{% endif %}
{% endif %}
    ADD LR9 LR9 {{ cr.w_rows }} ; DEC LR8 1 ; BNE LR8 CR1 feature ;;
    ADD LR4 LR4 LR15 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
