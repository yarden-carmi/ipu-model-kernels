{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% macro weightload() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{f}} {{qi}} ; ACC.ADD{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;; INC LR10 {{ s0_m }} ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;; INC LR6 {{ tiles }} ; DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 CR0 ; {{ weightload() }} ;; INC LR9 {{ (s0_k + 127) // 128 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{qi}} ; ACC.ADD.FIRST ;;
{% if (s0_k + 127) // 128 <= 32 %}
{% for chunk in range((s0_k + 127) // 128) %}
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; {{ weightload() }} ;;
    DEC LR3 1 ;;
    {% set count = (s0_k - chunk * 128) if loop.last else 128 %}
    {% if count > 1 %}
    {% if count == 2 %}DEC LR7 1 ;;
    {% elif count > 3 %}INC LR7 {{count - 3}} ;;
    {% endif %}
lane_{{chunk}}:
    {{ mac() }} ; {{ weightload() }} ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{chunk}} ;;
    {% endif %}
    {{ mac() }} ; INC LR3 1 ;;
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; {{ weightload() }} ;;
    DEC LR3 1 ; INC LR7 125 ;;
    BNE LR9 CR0 lane ;;
    {% if s0_k % 128 == 1 %}B last_lane ;;
    {% elif s0_k % 128 != 0 %}SET LR7 CR0 ;;
    {% if s0_k % 128 == 2 %}DEC LR7 1 ;;
    {% elif s0_k % 128 > 3 %}INC LR7 {{s0_k % 128 - 3}} ;;
    {% endif %}{% endif %}
lane:
    {{ mac() }} ; {{ weightload() }} ; INC LR3 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    {{ mac() }} ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
{% endif %}
    LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD ; SET LR7 CR0 ;;
    INC LR7 {{tiles}} ;; SUB LR7 LR7 LR6 ;; DEC LR7 1 ; LD.MULT R0 LR7 {{cr.bias}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_bias}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{f}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; BNE LR6 CR0 tile ;;
    INC LR8 {{(s0_k + 127) // 128}} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
