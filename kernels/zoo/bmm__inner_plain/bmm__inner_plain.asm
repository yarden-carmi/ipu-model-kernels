{# Stream the RHS rows in place, broadcasting successive query elements. #}
{% macro item(i, first, tag) %}
    BLT.S LR2 LR11 {{ tag }}_ready ;;
    SET LR2 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{{ tag }}_ready:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR2 1 ; INC LR4 {{ (n + 127) // 128 }} ;;
{% endmacro %}
{% macro chunk(tag, first) %}
    SET LR5 CR0 ;;
    INC LR5 126 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR2 1 ; INC LR4 {{ (n + 127) // 128 }} ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
{{ tag }}_loop:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; INC LR4 {{ (n + 127) // 128 }} ; DEC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BNE LR5 CR1 {{ tag }}_loop ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; DEC LR10 1 ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
batch:
    SET LR9 {{ cr.m }} ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
row:
{% for col in range((n + 127) // 128) %}
    SET LR3 LR1 ; SET LR4 LR7 ; SET LR2 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if col %}    INC LR4 {{ col }} ;; {% endif %}
    DEC LR2 1 ;;
{% if k % 128 == 0 %}
    SET LR6 {{ cr.achunks }} ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    {{ chunk('first_chunk_' ~ col, true) }}
    DEC LR6 1 ; BEQ LR6 CR1 chunks_done_{{ col }} ;;
chunks_{{ col }}:
    INC LR3 1 ; INC LR4 {{ (n + 127) // 128 }} ; SET LR2 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    {{ chunk('next_chunk_' ~ col, false) }}
    DEC LR6 1 ; BNE LR6 CR1 chunks_{{ col }} ;;
chunks_done_{{ col }}:
{% else %}
{% for i in range([k, 9] | min) %}
    {{ item(i, i == 0, 'first_' ~ col ~ '_' ~ i) }}
{% endfor %}
{% if k > 9 %}
    SET LR5 {{ cr.ngroups }} ;;
{% if k // 9 > 1 %}
groups_{{ col }}:
{% for i in range(9) %}
    {{ item(i, false, 'group_' ~ col ~ '_' ~ i) }}
{% endfor %}
    DEC LR5 1 ; BNE LR5 CR1 groups_{{ col }} ;;
{% endif %}
{% for i in range(k % 9) %}
    {{ item(i, false, 'tail_' ~ col ~ '_' ~ i) }}
{% endfor %}
{% endif %}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ; INC LR10 1 ;;
{% endfor %}
    ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    {# Transpose four columns at a time from the completed rows. #}
    SET LR12 CR0 ;;
transpose_group:
{% for tile in range((4*m + 127)//128) %}
{% for slot in range(4) %}
{% set lo = [0, tile*128-slot*m] | max %}
{% set hi = [m, (tile+1)*128-slot*m] | min %}
{% if hi > lo %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR12 ;;
{% if lo %}    INC LR3 {{ lo * ((n+127)//128) }} ;; {% endif %}
    INC LR4 {{ (slot*m + lo - tile*128) }} ; INC LR5 {{ slot }} ;;
    DEC LR4 1 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ hi-lo }} ;;
transpose_{{ tile }}_{{ slot }}:
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tails }}.H ; INC LR4 1 ; INC LR3 {{ (n+127)//128 }} ; DEC LR6 1 ; BNE LR6 CR1 transpose_{{ tile }}_{{ slot }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ;;
{% endfor %}
    INC LR12 4 ; BLT.S LR12 {{ cr.bstride }} transpose_group ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
