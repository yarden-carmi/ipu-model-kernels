{# LR0 = 0 always (slot, tmp row offset, ra_idx). LR4/LR5 = byte lists 0..7, LR12/LR13 = even dst, LR14/LR15 = odd dst. #}
{% macro scatter(dlo, dhi, qf) %}
    SET LR8 LR4 ; SET LR9 LR5 ;;
    SET LR10 {{ dlo }} ; SET LR11 {{ dhi }} ;;
    {% for k in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ qf }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ADDBI LRD8 8 ; ADDBI LRD10 16 ;;
    {% endfor %}
{% endmacro %}
{% if out0_d2 == 1 %}
    SET LR0 CR0 ;;
    LD.MULT R1 LR0 {{ cr.in1 }} ;;
{% endif %}
{% for h in range(out0_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    INC LR1 {{ h // 2 }} ; INC LR2 {{ h }} ; INC LR6 {{ 1 + 64 * (h % 2) }} ;;
    INC LR7 {{ h }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ scatter('LR14', 'LR15', cr.qf_out0) }}
    LD.MULT R0 LR2 {{ cr.in3 }} ;;
    {{ scatter('LR12', 'LR13', cr.qf_in3) }}
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% endfor %}
    HALT ;;
