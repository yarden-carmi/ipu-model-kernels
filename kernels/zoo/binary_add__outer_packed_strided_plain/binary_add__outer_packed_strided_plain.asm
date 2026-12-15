{% set G = (out0_d1 + 255) // 256 %}
{% set blast = out0_d1 - (G - 1) * 256 %}
{% set plast = blast * out0_d0 %}
{% set full_last = plast // 128 %}
{% set partial = plast % 128 %}
{% set valid_last = full_last + (1 if partial else 0) %}
{% set zero_last = 2 * out0_d0 - valid_last %}
{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro zrow() %}
    SET LR4 LR1 ; ACTIVATE.QUANTIZE identity {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR5 CR0 ;;
c_loop:
    SET LR6 CR0 ;;
{% if G > 1 %}
    BEQ LR6 {{ cr.g_last }} last_group ;;
g_loop:
    SET LR7 CR0 ;;
full_rows:
    {{ row('CR15.L') }}
    INC LR7 1 ; BLT.S LR7 {{ cr.run_last }} full_rows ;;
    INC LR6 1 ;; BLT.S LR6 {{ cr.g_last }} g_loop ;;
{% endif %}
last_group:
{% if full_last > 0 %}
    SET LR7 CR0 ;;
last_full:
    {{ row('CR15.L') }}
    INC LR7 1 ; BLT.S LR7 {{ cr.full_last_m1 }} last_full ;;
{% endif %}
{% if partial %}
    {{ row(cr.tail_mask ~ '.L') }}
{% endif %}
{% if zero_last > 0 %}
    SET LR7 CR0 ;;
zero_rows:
    {{ zrow() }}
    INC LR7 1 ; BLT.S LR7 {{ cr.zero_last_m1 }} zero_rows ;;
{% endif %}
    INC LR5 1 ;; BLT.S LR5 {{ cr.c_limit }} c_loop ;;
    HALT ;;
