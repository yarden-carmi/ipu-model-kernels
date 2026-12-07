{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR4 ;;
    INC LR4 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR4 ;;
    INC LR4 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR4 ;;
    INC LR4 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR4 ;;
    INC LR4 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR4 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR6 128 ;;
{% if chunks <= 32 %}
    SET LR5 {{ cr.minus_one }} ;;
plane_fast:
    {% for c in range(chunks) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.{% if c == chunks - 1 %}L{% else %}H{% endif %} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ cr.ds_pair }}.{% if c == chunks - 1 %}L{% else %}H{% endif %} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{% if c == chunks - 1 %}L{% else %}H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    {% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} plane_fast ;;
    HALT ;;
{% else %}
plane:
    SET LR2 CR0 ;;
chunk:
    BEQ LR2 {{ cr.last }} final_chunk ;;
    {{ row(cr.ds_pair ~ '.H') }}
    BEQ LR0 CR0 chunk ;;
final_chunk:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} plane ;;
    HALT ;;
{% endif %}
