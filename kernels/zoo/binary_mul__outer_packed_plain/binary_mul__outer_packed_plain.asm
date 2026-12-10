{% macro row(ds) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
{% macro group(tag, ds) %}
    SET LR5 CR0 ;;
    BEQ LR5 {{ cr.chunks_minus1 }} tail_{{ tag }} ;;
chunk_{{ tag }}:
    {{ row(cr.full ~ '.L') }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.chunks_minus1 }} chunk_{{ tag }} ;;
tail_{{ tag }}:
    {{ row(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
block:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
channel:
    {% set groups = (in0_d3 + 8) // 9 %}
    {% set chunks = (9 * in0_d2 + 127) // 128 %}
    {% if groups <= 32 and chunks <= 32 and groups * chunks <= 32 %}
    {% for g in range(groups) %}
      {% for c in range(chunks) %}
        {% if g < groups - 1 %}
          {{ row(cr.regular_tail ~ '.L' if c == chunks - 1 else cr.full ~ '.L') }}
        {% else %}
          {% set valid = ((in0_d3 - 1) % 9 + 1) * in0_d2 %}
          {% if c < valid // 128 %}
            {{ row(cr.full ~ '.L') }}
          {% elif c == valid // 128 %}
            {{ row(cr.last_tail ~ '.L') }}
          {% else %}
            {{ row(cr.last_tail ~ '.H') }}
          {% endif %}
        {% endif %}
      {% endfor %}
    {% endfor %}
    {% else %}
    SET LR6 CR0 ;;
    BEQ LR6 {{ cr.groups_minus1 }} last_group ;;
group_loop:
    {{ group('regular', cr.regular_tail ~ '.L') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.groups_minus1 }} group_loop ;;
last_group:
    SET LR5 CR0 ;;
last_chunk:
    BLT.S LR5 LR7 last_full_row ;;
    BEQ LR5 LR7 last_partial_row ;;
    {{ row(cr.last_tail ~ '.H') }}
    B last_next ;;
last_full_row:
    {{ row(cr.full ~ '.L') }}
    B last_next ;;
last_partial_row:
    {{ row(cr.last_tail ~ '.L') }}
last_next:
    BEQ LR5 {{ cr.chunks_minus1 }} last_done ;;
    INC LR5 1 ; B last_chunk ;;
last_done:
    {% endif %}
    INC LR2 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.inner }} finished ;;
    BLT.S LR2 {{ cr.lanes }} channel ;;
    SET LR2 CR0 ; INC LR1 1 ; B block ;;
finished:
    INC LR9 1 ;;
    BLT.S LR9 LR10 batch ;;
    HALT ;;
