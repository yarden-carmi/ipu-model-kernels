{% if n == 128 and k % 128 == 0 %}
{# Full-width RHS rows are contiguous even across nine-item groups. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; INC LR11 125 ;;
fast_batch:
    SET LR9 {{ cr.m }} ;;
fast_row:
    SET LR3 LR1 ; SET LR4 LR7 ; SET LR5 {{ cr.achunks }} ;;
    SET LR2 CR0 ; DEC LR4 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR4 1 ;;
    B fast_loop ;;
fast_chunk:
    SET LR2 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR4 1 ;;
fast_loop:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR2 LR11 fast_loop ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; INC LR3 1 ; DEC LR5 1 ; BNE LR5 CR1 fast_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 fast_row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 fast_batch ;;
    HALT ;;
{% else %}
{# Stream the nine packed RHS items in each padded row group. #}
{% macro item(i, first, tag) %}
    BLT.S LR2 LR11 {{ tag }}_ready ;;
    SET LR2 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{{ tag }}_ready:
{% if n == 64 %}
    SET LR6 {{ 'LR12' if i % 2 else 'CR0' }} ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR6 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR2 1 {% if i % 2 or i == 8 %}; INC LR4 1 {% endif %};;
{% else %}
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR6 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR2 1 ; INC LR4 {{ (n + 127) // 128 }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; DEC LR10 1 ; SET LR12 CR0 ;;
    INC LR12 64 ;;
batch:
    SET LR9 {{ cr.m }} ;;
row:
    SET LR3 LR1 ; SET LR4 LR7 ; SET LR2 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    SET LR6 CR0 ; DEC LR2 1 ;;
{% set count = [k, 9] | min %}
{% for i in range(count) %}
    {{ item(i, i == 0, 'first_' ~ i) }}
{% endfor %}
{% if k > 9 %}
    SET LR5 {{ cr.ngroups }} ;;
{% if k // 9 > 1 %}
groups:
{% for i in range(9) %}
    {{ item(i, false, 'group_' ~ i) }}
{% endfor %}
    DEC LR5 1 ; BNE LR5 CR1 groups ;;
{% endif %}
{% for i in range(k % 9) %}
    {{ item(i, false, 'tail_' ~ i) }}
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
{% endif %}
