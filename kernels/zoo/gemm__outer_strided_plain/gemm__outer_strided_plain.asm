{# Accumulate scalar products into the packed output row, one lane at a time. #}
{% macro channel(tag) %}
    SET LR9 CR0 ; SET LR13 CR0 ; SET LR7 {{ cr.m }} ;;
pixel_{{ tag }}:
    ADD LR2 LR8 LR9 ; SET LR12 {{ cr.k }} ;;
    SUB LR2 LR2 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.tiles }} ;;
feature_{{ tag }}:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.tiles }} ; DEC LR12 1 ; BNE LR12 CR1 feature_{{ tag }} ;;
    BEQ LR3 {{ cr.last }} full_{{ tag }} ;;
    INC LR3 1 ; B next_{{ tag }} ;;
full_{{ tag }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR3 CR0 ;;
next_{{ tag }}:
    DEC LR7 1 ; BEQ LR7 CR1 end_{{ tag }} ;;
    SUB LR4 LR4 LR14 ; INC LR13 1 ; BLT.S LR13 {{ cr.lanes }} pixel_{{ tag }} ;;
    SET LR13 CR0 ; INC LR9 1 ; B pixel_{{ tag }} ;;
end_{{ tag }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 LR11 ;;
batch:
    SET LR6 {{ cr.pairs }} ; SET LR4 {{ cr.minusone }} ;;
{% if n // 2 %}
pair:
    SET LR3 CR0 ;;
    {{ channel('a') }}
    {{ channel('b') }}
{% if (2 * m) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    DEC LR6 1 ; BNE LR6 CR1 pair ;;
{% endif %}
{% if n % 2 %}
    SET LR3 CR0 ;;
    {{ channel('last') }}
{% if m % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
{% endif %}
    ADD LR8 LR8 LR1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
