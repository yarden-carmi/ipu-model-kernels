{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR12 {{ cr.batches }} ;;
batch:
    SET LR9 CR0 ; SET LR13 {{ cr.n }} ;;
feature:
    SET LR10 LR8 ; SET LR14 {{ cr.height }} ;;
row:
{% for tile in range((in0_d3 + 127) // 128) %}
    SET LR11 CR0 ; SET LR15 {{ cr.tile_count if not loop.last else cr.tail_count }} ;;
pixel{{ tile }}:
    SET LR6 LR10 ; SET LR7 LR9 ; SET LR4 {{ cr.chunks }} {% if chunks == 1 %}; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; INC LR7 1 ; {% if chunks == 1 %}LD.MULT R0 LR7 {{ cr.w }}{% else %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
chunk{{ tile }}:
{% if chunks != 1 %}
    LD.MULT R0 LR7 {{ cr.w }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
{% if chunks == 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR7 1 ; DEC LR4 1 ; BNE LR4 CR1 chunk{{ tile }} ;;
{% endif %}
    ADD LR10 LR10 {{ cr.chunks }} ; INC LR11 1 ; DEC LR15 1 ; BNE LR15 CR1 pixel{{ tile }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.full if not loop.last else cr.tail) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
    DEC LR14 1 ; BNE LR14 CR1 row ;;
    ADD LR9 LR9 LR1 ; DEC LR13 1 ; BNE LR13 CR1 feature ;;
    ADD LR8 LR8 LR2 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
