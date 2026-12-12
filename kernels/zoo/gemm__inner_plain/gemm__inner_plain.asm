{% set chunks = (s0_k + 127) // 128 %}
{% set last_count = (s0_k - 1) % 128 + 1 %}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro mac(lane, more=true) %}
    MULT.RC.VE LR0 {{lane}} 0 LR0 {{f}} {{q}} ; ACC.ADD{% if more %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR8 {{cr.s0_m}} ; SET LR13 CR0 ;;
    SET LR14 CR0 ; INC LR13 127 ; SUB LR5 LR0 CR1 ;;
    SET LR7 LR5 ; INC LR14 {{last_count - 1}} ; SET LR9 {{cr.full_limit}} ;;
row:
    SET LR4 CR0 ; SET LR11 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; SET LR6 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - 128*j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{cr.in0}} ; SUB LR3 LR0 CR1 ;;
{% if count > 1 %}
lane_{{j}}:
    {{mac('LR3')}} ; INC LR3 1 ; BLT.S LR3 {{'LR9' if count == 128 else cr.tail_limit}} lane_{{j}} ;;
{% endif %}
    {{mac('LR13' if count == 128 else 'LR14', not loop.last)}}{% if loop.last %} ; ADD LR2 LR7 CR1 ; LD.MULT R0 LR2 {{cr.in1}}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD ; INC LR4 1 ;;
{% if s0_n % 128 %}
    BEQ LR11 CR1 tail ;;
{% endif %}
{% if s0_n >= 128 %}
    {{store(cr.full)}} ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
{% if s0_n % 128 %}
    B next_row ;;
{% endif %}
{% endif %}
{% if s0_n % 128 %}
tail:
    {{store(cr.tail)}} ;;
next_row:
{% endif %}
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
