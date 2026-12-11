{# Mask the edge fragments of a misaligned head. Keep fragments from
   different source rows separate so their quantization scales never mix. #}
{% macro pack(tag, input, qf, step, rows) %}
    SET LR4 LR1 ; SET LR7 {{ rows }} ;;
{{ tag }}_row:
    SET LR5 LR4 ; SET LR8 {{ cr.k }} ; SET LR10 LR2 ;;
{{ tag }}_chunk:
    LD.MULT R0 LR5 {{ input }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.outds }}.L {{ qf }}.L ; ACC.ADD.FIRST ;;
    SUB LR9 LR10 CR1 ;;
{{ tag }}_lane:
    MULT.EE LR10 CR1 0 LR0 {{ cr.dotds }}.H {{ qf }}.L ; AGG.SUM.FIRST LR9 {{ cr.dotds }}.H ;
    INC LR10 1 ; INC LR9 1 ; DEC LR8 1 ; BEQ LR8 CR1 {{ tag }}_tail ;;
    BLT.S LR10 LR12 {{ tag }}_lane ;;
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ qf }}.L {{ cr.packed }} LR11 ; INC LR11 1 ; INC LR5 1 ; SET LR10 CR0 ; B {{ tag }}_chunk ;;
{{ tag }}_tail:
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ qf }}.L {{ cr.packed }} LR11 ;
    INC LR11 1 ; ADD LR4 LR4 {{ step }} ; DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_row ;;
{% endmacro %}

{% macro dot(first, ds) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR9 {{ ds }} ;
{%- endmacro %}

{# Split a packed plane at both the output word and the key-row boundary.
   Only the former emits a store. The single-chunk segment loads one ahead. #}
{% macro compute(tag, a, b, staged, wide) %}
{{ tag }}:
    SET LR4 {{ 'CR0' if staged else 'LR1' }} ; SET LR7 {{ cr.m }} ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
{{ tag }}_row:
    SET LR5 LR14 ; SET LR8 {{ cr.n }} ;
    {% if not wide %}LD.MULT.CYCLIC LR4 {{ a }} LR0 ;{% endif %} ;;
{{ tag }}_seg:
{% if not wide %}
    SUB LR10 LR15 LR9 ;;
    BLT.S LR10 LR8 {{ tag }}_ready ;;
    SET LR10 LR8 ;;
{{ tag }}_ready:
    SUB LR8 LR8 LR10 ; LD.MULT R0 LR5 {{ b }} ;;
    DEC LR10 1 ; BEQ LR10 CR1 {{ tag }}_last ;;
{{ tag }}_dot:
    {{ dot(true,cr.dotds ~ '.L') }} INC LR9 1 ; {{ 'INC LR5 1' if staged else 'ADD LR5 LR5 ' ~ cr.rowstep ~ '.H' }} ;
    DEC LR10 1 ; LD.MULT R0 LR5 {{ b }} ; BLT.S CR1 LR10 {{ tag }}_dot ;;
{{ tag }}_last:
    {{ dot(true,cr.dotds ~ '.L') }} INC LR9 1 ; {{ 'INC LR5 1' if staged else 'ADD LR5 LR5 ' ~ cr.rowstep ~ '.H' }} ;;
{% else %}
    SET LR11 LR4 ; SET LR13 LR5 ; {% if staged %}ADD LR10 LR2 {{ cr.k }}{% else %}SET LR10 {{ cr.k }}{% endif %} ;;
    LD.MULT.CYCLIC LR11 {{ a }} LR0 ; INC LR9 1 ;;
    LD.MULT R0 LR13 {{ b }} ;;
    {{ dot(true,cr.outds ~ '.L') }} {% if staged %}BGE.S LR12 LR10 {{ tag }}_finish{% endif %} ;;
{{ tag }}_more:
    INC LR11 1 ; INC LR13 1 ; DEC LR10 128 ;;
    LD.MULT.CYCLIC LR11 {{ a }} LR0 ;;
    LD.MULT R0 LR13 {{ b }} ; BLT.S LR12 LR10 {{ tag }}_full ;;
    {{ dot(false,(cr.outds if staged else cr.dotds) ~ '.L') }} ;;
{{ tag }}_finish:
    DEC LR8 1 ;
    {% if staged %}SET LR5 LR13 ;{% else %}ADD LR5 LR5 {{ cr.rowstep }}.H ;{% endif %} ;;
    {% if staged %}INC LR5 1 ;;{% endif %}
    B {{ tag }}_written ;;
{{ tag }}_full:
    {{ dot(false,cr.outds ~ '.L') }} B {{ tag }}_more ;;
{{ tag }}_written:
{% endif %}
    BNE LR9 LR15 {{ tag }}_resume ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
{{ tag }}_resume:
    BNE LR8 CR0 {{ tag }}_seg ;;
    {% if staged and wide %}SET LR4 LR11 ;;{% endif %}
    {{ 'INC LR4 1' if staged else 'ADD LR4 LR4 ' ~ cr.rowstep ~ '.L' }} ; DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_row ;;
    BLT.S LR9 CR0 next_head ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B next_head ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SUB LR6 LR0 CR1 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR15 CR0 ;;
    INC LR15 127 ;;
head:
    SET LR14 LR1 ; BNE LR2 CR0 rebase ;;
    BLT.S LR12 {{ cr.k }} direct_wide ;;
{{ compute('direct',cr.in0,cr.in1,false,false) }}
{{ compute('direct_wide',cr.in0,cr.in1,false,true) }}
rebase:
    SUB LR11 LR0 CR1 ;;
    {{ pack('queries',cr.in0,cr.qf_in0,cr.rowstep ~ '.L',cr.m) }}
    ADD LR14 LR11 CR1 ;;
    {{ pack('keys',cr.in1,cr.qf_in1,cr.rowstep ~ '.H',cr.n) }}
{{ compute('packed_wide',cr.packed,cr.packed,true,true) }}
next_head:
    DEC LR3 1 ; BEQ LR3 CR1 done ;;
    ADD LR2 LR2 {{ cr.k }} ;;
advance_head:
    BLT.S LR2 LR12 head ;;
    DEC LR2 128 ; INC LR1 1 ; B advance_head ;;
done:
    HALT ;;
