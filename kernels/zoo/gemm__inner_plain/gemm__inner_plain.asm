{# Input K lanes are broadcast against a row of output-channel weights. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false, more=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR3 1{% if more %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 lane{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ; INC LR12 128 ;;
    DEC LR12 1 ; DEC LR5 1 ; SET LR11 CR0 ; BNE {{ cr.qf_in0 }} LR13 row ;;
    SET LR11 {{ cr.panel_rows }} ;;
row:
    SET LR4 LR11 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ; {{ load('LR0') }} ;;
    {{ mac('CR1', first=true) }}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 LR12 ; BNE LR9 CR0 prepare ;;
    SET LR7 {{ cr.last }} ;;
prepare:
    {{ load('LR0') }} ; DEC LR3 1 ; BEQ LR7 CR0 last_lane ;;
    DEC LR7 2 ;;
lane:
    {{ mac('LR3', more=true) }}
last_lane:
    {{ mac('LR3') }}
    BNE LR9 CR0 chunk ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR11 LR12 ;;
    DEC LR11 1 ;;
transpose_column:
{% for chunk in range(4) %}
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% for step in range(chunk * 4) %}
    INC LR2 128 ;;
{% endfor %}
    INC LR2 3 ; LD.MULT R0 LR2 {{ cr.out0 }} ;;
transpose_row_{{ chunk }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.H ; INC LR2 4 ; INC LR7 1 ; LD.MULT R0 LR2 {{ cr.out0 }} ; BLT.S LR7 LR11 transpose_row_{{ chunk }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; ADD LR6 LR5 {{ cr.tiles }} ;;
    INC LR6 252 ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR6 ; INC LR5 1 ;;
{% endfor %}
    INC LR3 1 ; SET LR9 CR0 ;;
    INC LR9 64 ;;
    BNE LR3 LR9 transpose_continue ;;
    INC LR5 128 ;;
    INC LR5 128 ;;
transpose_continue:
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR3 LR9 transpose_column ;;
    HALT ;;
