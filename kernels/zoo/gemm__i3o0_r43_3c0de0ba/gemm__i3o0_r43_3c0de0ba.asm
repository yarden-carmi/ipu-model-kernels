    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    DEC LR7 1 ; SET LR14 {{ cr.n }} ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR4 CR0 ;;
    ADD LR15 LR15 LR1 ; ADD LR4 LR15 LR1 ;;
{% set chunks = (in0_d1 + 1) // 2 %}
{% set slots = ['LR0', 'LR1', 'LR15', 'LR4'] %}
feature:
    SET LR8 {{ cr.tiles }} ; SET LR12 CR0 ;;
{% if chunks <= 4 %}
    SET LR3 LR13 ;;
    DEC LR3 1 ;;
{% for j in range(chunks) %}
    LD.MULT.CYCLIC LR3 {{ cr.w }} {{ slots[j] }} ; INC LR3 1 ;;
{% endfor %}
{% endif %}
tile:
    LD.MULT R1 LR6 {{ cr.b }} ; SET LR2 CR0 ; SET LR9 {{ cr.eight }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
pixel:
    SET LR10 {{ cr.batch }} ; SET LR11 CR0 ;;
batch:
{% if chunks <= 4 %}
    ADD LR3 LR11 LR12 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% for j in range(chunks) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
{% endfor %}
{% else %}
    ADD LR3 LR11 LR12 ; SET LR4 LR13 ; SET LR5 {{ cr.chunks }} ;;
    DEC LR3 1 ; DEC LR4 1 ;;
chunk:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; DEC LR5 1 ;;
    BNE LR5 CR0 chunk ;;
{% endif %}
    INC LR2 1 ; ADD LR11 LR11 {{ cr.batchstride }} ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR9 1 ;;
    BNE LR9 CR0 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR8 1 ;;
    BNE LR8 CR0 tile ;;
    ADD LR13 LR13 {{ cr.chunks }} ; INC LR6 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 feature ;;
    HALT ;;
