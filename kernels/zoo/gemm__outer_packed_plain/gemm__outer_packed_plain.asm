{% if in0_d0 == 1 %}
{% macro dot_tile(count, label, ds) %}
    SET LR6 {{ cr.minusone }} ; SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ count }} ;;
{{ label }}_channel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR8 ; INC LR4 1 ; SET LR3 {{ cr.dot_chunks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; DEC LR3 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% if k > 32 %}
{{ label }}_chunk:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 1 ; DEC LR3 1 ; LD.MULT R0 LR4 {{ cr.w }} ; BNE LR3 CR1 {{ label }}_chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
    INC LR7 1 ; BLT.S LR7 LR11 {{ label }}_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
dot_row:
    SET LR4 {{ cr.minusone }} ;;
{% if n // 128 %}
    SET LR9 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ n // 128 }} ;;
dot_tile_loop:
    {{ dot_tile(128, 'full', cr.full) }}
    INC LR9 1 ; BLT.S LR9 LR12 dot_tile_loop ;;
{% endif %}
{% if n % 128 %}
    {{ dot_tile(n % 128, 'tail', cr.tail) }}
{% endif %}
    ADD LR8 LR8 {{ cr.dot_chunks }} ; DEC LR10 1 ; BNE LR10 CR1 dot_row ;;
    HALT ;;
{% else %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
{% if k >= 32 %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% for i in range(32) %}
    {{ mac() }}{% if i == 29 %} ; DEC LR7 1{% elif i == 30 %} ; INC LR2 1{% elif i == 31 %} ; BNE LR7 CR0 chunk{% endif %} ;;
{% endfor %}
{% endif %}
{% if k % 32 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% for i in range(k % 32) %}
    {{ mac() }} ;;
{% endfor %}
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR8 LR2 ; {% if k % 32 %}INC LR8 1 ; {% endif %}DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
{% endif %}
