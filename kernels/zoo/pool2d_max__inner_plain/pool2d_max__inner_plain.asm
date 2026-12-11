{% set segments = (in0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.masks ~ '.L' %}
{% set edge = cr.masks ~ '.H' %}
{% macro tap(index, mask, ds, acc) %}MULT.RC.VE {{ index }} CR1 0 {{ mask }} {{ ds }} {{ q }} ; {{ acc }}{% endmacro %}

{# Even lanes of the four-tap maximum are the finished 2x2 windows.
   A row-sized round trip exposes them to the stride unit; max selects an
   input value, so keep the input format until the final store. #}
{% macro pool(scratch_row) %}
    ADD LR5 LR0 {{ cr.segments }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8 ;;
    {{ tap('LR8', 'LR8', full, 'ACC.MAX.FIRST') }} ; INC LR0 1 ;;
    {{ tap('LR9', 'LR10', edge, 'ACC.MAX') }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {{ tap('LR8', 'LR8', full, 'ACC.MAX') }} ;;
    {{ tap('LR9', 'LR10', edge, 'ACC.MAX') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ scratch_row }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR12 CR1 ;;
    INC LR12 1 ;;
batch:
    SET LR6 CR0 ;;
channel:
    SET LR2 LR1 ; SET LR3 CR0 ;;
row:
    {{ pool('LR8') }}
    {% if segments == 2 %}{{ pool('LR9') }}{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR8 ; INC LR0 {{ segments }} ;;
    {{ tap('LR8', 'LR8', full, 'ACC.STRIDE 64 on off LR8') }}{% if segments == 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% endif %} ;;
    {% if segments == 2 %}
    {{ tap('LR8', 'LR8', full, 'ACC.STRIDE 64 on off LR12') }} ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR2 ;;
    ADD LR2 LR2 {{ cr.channels }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.height }} row ;;
    ADD LR0 LR0 {{ cr.input_fix }} ; INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
    ADD LR1 LR1 {{ cr.output_fix }} ; INC LR7 1 ;;
    BLT.S LR7 LR11 batch ;;
    HALT ;;
