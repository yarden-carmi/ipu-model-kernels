{% if m == 1 %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR2 1 ; SUB LR3 LR3 {{ cr.pitch }} ;;
single_chunk:
    LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pitch }} ;;
    SET LR6 CR0 ;;
single_k:
    LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pitch }} ; INC LR6 1 ; BLT.S LR6 {{ cr.k_last }} single_k ;;
{% if n > 128 %}
    BLT.S LR5 LR15 single_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
{% if n > 128 %}
single_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR5 1 ; SET LR3 CR0 ;;
single_next:
    INC LR4 1 ; SUB LR3 LR3 {{ cr.pitch }} ; B single_chunk ;;
{% endif %}
{% else %}
{% macro segment(y, start, count, tag) %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 {{ (y * in0_d3 + start) % 128 }} ;;
{{ tag }}_pixel:
    SET LR2 CR0 ; SET LR3 LR12 ; SET LR6 CR0 ;;
    DEC LR2 1 ; INC LR3 {{ (y * in0_d3 + start) // 128 }} ;;
    SUB LR3 LR3 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pitch }} ;;
{{ tag }}_k:
    LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pitch }} ; INC LR6 1 ; BLT.S LR6 {{ cr.k_last }} {{ tag }}_k ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR7 1 ; INC LR8 1 ;;
    SET LR9 CR0 ;;
    INC LR9 {{ count }} ;;
    BLT.S LR8 LR9 {{ tag }}_pixel ;;
{% endmacro %}
{% macro rows(num, prefix) %}
{% for y in range(num) %}
{% set first = [in0_d3, 128 - (y * in0_d3) % 128] | min %}
{{ segment(y, 0, first, prefix ~ y ~ 'a') }}
{% if first < in0_d3 %}{{ segment(y, first, in0_d3 - first, prefix ~ y ~ 'b') }}{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; DEC LR4 1 ;;
{% if in0_d2 // 8 > 0 %}
spatial_group:
    {{ rows(8, 'g') }}
    INC LR12 {{ ((8 * in0_d3 + 511) // 512) * 4 }} ; INC LR10 1 ;;
    SET LR11 CR0 ;;
    INC LR11 {{ in0_d2 // 8 }} ;;
    BLT.S LR10 LR11 spatial_group ;;
{% endif %}
{{ rows(in0_d2 % 8, 't') }}
    HALT ;;
{% endif %}
