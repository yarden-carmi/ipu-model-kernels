{% macro plane(id) %}
    ADD LR2 LR8 LR9 ; SET LR7 {{ cr.chunks }} ;;
    SUB LR2 LR2 {{ cr.pitch }} ;;
{{ id }}_chunk:
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 CR0 ;;
    INC LR4 1 ; DEC LR3 1 ;;
    SET LR13 {{ cr.k }} ;;
{% if k > 128 %}
    BEQ LR7 CR1 {{ id }}_last_chunk ;;
    SET LR13 CR0 ;;
    INC LR13 128 ; B {{ id }}_start ;;
{{ id }}_last_chunk:
    SET LR13 CR0 ;;
    INC LR13 {{ (k - 1) % 128 + 1 }} ;;
{{ id }}_start:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% endif %}
{{ id }}_tap:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.pitch }} ;;
    DEC LR13 1 ; BEQ LR13 CR1 {{ id }}_final ;;
{{ id }}_loop:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.pitch }} ; INC LR3 1 ; DEC LR13 1 ; BNE LR13 CR1 {{ id }}_loop ;;
{{ id }}_final:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    DEC LR7 1 ; BNE LR7 CR1 {{ id }}_chunk ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR6 CR0 ; SET LR10 {{ cr.n }} ;;
channel:
    SET LR8 CR0 ; SET LR11 {{ cr.pitch }} ;;
spatial:
    SET LR4 LR6 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ plane('high') }}
    {{ plane('low') }}
    BEQ LR11 CR1 spatial_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spatial_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; DEC LR11 1 ; B spatial ;;
spatial_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spatial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR6 LR6 {{ cr.wpitch }} ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR9 LR9 {{ cr.batch_pitch }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
