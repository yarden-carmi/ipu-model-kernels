{% macro product(first) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full_tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro finish(half) %}
    {{ product(s0_k == 1) }} ACTIVATE.QUANTIZE identity {{ cr.full_tail }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ; LD.MULT.CYCLIC LR12 {{ cr.bias }} LR11 ; {% if s0_k > 1 %}INC LR9 1 ;{% endif %} ;;
    LD.MULT R1 LR0 {{ cr.dot }} ; INC LR12 1 ;;
    MULT.VE LR11 {{ cr.scale }} 0 LR0 {{ cr.full_tail }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.full_tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_tail }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 128 ;;
batch:
    SET LR3 LR1 ; SET LR4 CR0 ; {% if s2_inner == s0_m * s0_n %}SET LR12 CR0 ;{% endif %} ;;
query:
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR5 LR2 ; SET LR6 CR0 ;;
tile:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; SET LR7 LR5 ; SET LR9 CR0 ; SET LR10 {{ cr.feature_tile }}.L ;;
    {% if s0_k > 1 %}
    {{ product(true) }} LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 LR13 ; DEC LR10 3 ;;
    {% if s0_k > 2 %}
feature:
    {{ product(false) }} LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 LR13 ; INC LR9 1 ; BLT.S LR9 LR10 feature ;;
    {% endif %}
    {% endif %}
    {% if s0_n % 128 and s0_n > 128 %}
    BEQ LR6 {{ cr.feature_tile }}.H tail ;;
    {{ finish('L') }}
    B advance ;;
tail:
    {% endif %}
    {{ finish('H' if s0_n % 128 else 'L') }}
advance:
    {% if s2_inner != s0_m * s0_n %}
    BNE LR12 LR15 bias_ready ;;
    SET LR12 CR0 ;;
bias_ready:
    {% endif %}
    {% if s0_n > 128 %}
    INC LR5 1 ; INC LR8 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.feature_tile }}.H tile ;;
    {% endif %}
    ADD LR3 LR3 {{ cr.batch_bounds }}.L ; INC LR4 1 ; {% if s0_n <= 128 %}INC LR8 1 ;{% endif %} BLT.S LR4 {{ cr.last_query }} query ;;
    ADD LR2 LR2 LR14 ; INC LR1 1 ; BLT.S LR1 {{ cr.batch_bounds }}.H batch ;;
    HALT ;;
