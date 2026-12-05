{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    SET LR14 LR11 ;;
    DEC LR5 1 ; SET LR13 {{ cr.nm1 }} ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
feature:
    SET LR12 {{ cr.m }} ; SET LR11 CR0 ; SET LR4 LR10 ;;
tile:
    SET LR4 LR10 ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for c in range(chunks) %}
{% for digit in range(1) %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR11 ;;
    SET LR3 CR0 ; SET LR9 LR12 ;;
    DEC LR3 1 ;;
    {% if m % 128 %}BLT.S LR12 {{ cr.width }} short_{{ c }}_{{ digit }} ;;
    SET LR9 {{ cr.width }} ;;
short_{{ c }}_{{ digit }}:{% else %}SET LR9 {{ cr.width }} ;;
    {% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR9 1 ;;
    BEQ LR9 CR0 last_{{ c }}_{{ digit }} ;;
pixel_{{ c }}_{{ digit }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR3 1 ; ADD LR6 LR6 {{ cr.chunks }} ; DEC LR9 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR9 CR1 pixel_{{ c }}_{{ digit }} ;;
last_{{ c }}_{{ digit }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR3 1 ; INC LR11 1 ;;
{% endfor %}
{% endfor %}
    {% if m % 128 %}BLT.S LR12 {{ cr.width }} tail_store ;;{% endif %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    SUB LR12 LR12 {{ cr.width }} ; ADD LR11 LR11 {{ cr.tileadvance }} ; BNE LR12 CR0 tile ;;
    B next_feature ;;
    {% if m % 128 %}tail_store:
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    {% endif %}
next_feature:
    ADD LR10 LR10 {{ cr.wrows }} ; SET LR4 LR10 ; DEC LR13 1 ; BNE LR13 CR0 feature ;;
    HALT ;;
