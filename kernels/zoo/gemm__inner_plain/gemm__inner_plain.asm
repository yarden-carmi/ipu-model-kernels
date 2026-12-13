{# Input K lanes are broadcast against a row of output-channel weights. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false, more=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR3 1{% if more %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 lane{% endif %} ;;
{% endmacro %}
{% macro save(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR14 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tmp2 }} LR5 ;;
{% endmacro %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR14 {{ cr.panel_rows }} ;;
    ADD LR14 LR14 {{ cr.panel_rows }} ;;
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
    {{ save(cr.full ~ '.L') }}
    B tile ;;
last_tile:
    {{ save(cr.tail ~ '.L') }}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    {{ number('LR15', out0_d0) }}
transpose_batch:
    SET LR3 CR0 ; SET LR4 LR8 ; SET LR7 CR0 ;;
    {{ number('LR14', out0_d2) }}
transpose_channel:
    SET LR2 LR4 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ number('LR6', out0_d1) }}
transpose_row:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.H ; DEC LR6 1 ; LD.MULT R0 LR2 {{ cr.tmp2 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR7 {{ cr.full }}.H ; ADD LR2 LR2 {{ cr.tiles }} ; LD.MULT R0 LR2 {{ cr.tmp }} ; BEQ LR7 LR12 transpose_full ;;
    INC LR7 1 ; BNE LR6 CR0 transpose_row ;;
    B transpose_channel_end ;;
transpose_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ;;
    BNE LR6 CR0 transpose_row ;;
transpose_channel_end:
    DEC LR14 1 ; BEQ LR14 CR0 transpose_batch_end ;;
    BEQ LR3 LR12 transpose_next_tile ;;
    INC LR3 1 ; B transpose_channel ;;
transpose_next_tile:
    SET LR3 CR0 ; INC LR4 1 ; B transpose_channel ;;
transpose_batch_end:
    {% if (out0_d1 * out0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    {% endif %}
    {{ number('LR9', out0_d1 * ((out0_d2 + 127) // 128)) }}
    ADD LR8 LR8 LR9 ; DEC LR15 1 ; BNE LR15 CR0 transpose_batch ;;
    HALT ;;
