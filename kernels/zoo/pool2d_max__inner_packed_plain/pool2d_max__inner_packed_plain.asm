{# LR1: next input row; LR2: output row. LR4..7: cyclic slot bases. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set wide = in0_d3 == 224 %}
{% macro load(slot) %}
LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slot }} ; INC LR1 1
{%- endmacro %}
{% macro pool(top, bottom, scratch, ds, prefetch='') %}
    MULT.RC.VE {{ top }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX.FIRST ; INC {{ top }} 1 {{ prefetch }} ;;
    MULT.RC.VE {{ top }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; DEC {{ top }} 1 ;;
    MULT.RC.VE {{ bottom }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; INC {{ bottom }} 1 ;;
    MULT.RC.VE {{ bottom }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.partial }} {{ scratch }} ; DEC {{ bottom }} 1 ;;
{% endmacro %}
{% macro emit(prefetch='') %}
    LD.MULT R0 LR0 {{ cr.partial }} ;;
    {% if wide %}MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT R0 LR3 {{ cr.partial }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR8' if wide else 'LR0' }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {{ prefetch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ; DEC LR1 1 ; SET LR7 CR0 ;;
    ADD LR6 LR5 LR5 ; SET LR8 CR1 ;;
    ADD LR7 LR6 LR5 ;;
    INC LR8 1 ; DEC LR2 1 ; SET LR9 CR0 ;;
{% if wide %}
    INC LR9 224 ; SET LR11 LR7 ; SET LR13 CR0 ;;
    ADD LR10 LR9 LR5 ; INC LR11 64 ; INC LR13 64 ;;
    SET LR12 LR5 ; SET LR14 LR6 ;;
    INC LR12 32 ; INC LR14 32 ;;
tiles:
    {{ load('LR4') }} ;;
    {{ load('LR5') }} ;;
    {{ load('LR6') }} ;;
    {{ pool('LR4', 'LR9', 'LR0', full, '; ' ~ load('LR7')) }}
    {{ pool('LR5', 'LR10', 'LR3', cr.tail ~ '.L') }}
    {{ emit('; ' ~ load('LR4')) }}
    {{ load('LR5') }} ;;
    {{ pool('LR11', 'LR12', 'LR0', full, '; ' ~ load('LR6')) }}
    {{ pool('LR13', 'LR14', 'LR3', cr.tail ~ '.L') }}
    {{ emit() }}
{% else %}
tiles:
    {{ load('LR4') }} ;;
    {{ load('LR5') }} ;;
    {{ pool('LR4', 'LR5', 'LR0', cr.tail ~ '.L') }}
    {{ emit() }}
{% endif %}
    BLT.S LR2 {{ cr.last }} tiles ;;
    HALT ;;
