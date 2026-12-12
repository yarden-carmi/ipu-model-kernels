{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% macro taps(label, count) %}
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR7 CR0 ; SET LR8 CR0 ;;
{% if count > 32 %}
    INC LR8 {{count - 1}} ; INC LR1 1 ;;
tap_{{label}}:
    {{tap(' ; INC LR7 1 ; BLT.S LR7 LR8 tap_' ~ label)}}
{% else %}
    INC LR1 1 ;;
{% for lane in range(count) %}
    {{tap(' ; INC LR7 1' if not loop.last else '')}}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro tap(control) %}
{% for digit in range(3) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1{% if loop.last %}{{control}}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR0 1 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
row:
    SET LR2 CR0 ; SET LR4 CR0 ;;
group:
    SET LR1 LR10 ; LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
{% for digit in range(2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
{% endfor %}
{% if k // 128 <= 8 %}
{% for chunk in range(k // 128) %}
    {{taps('full_' ~ chunk, 128)}}
{% endfor %}
{% else %}
    SET LR6 CR0 ;; INC LR6 {{k // 128}} ;;
chunk:
    {{taps('full', 128)}}
    DEC LR6 1 ;; BNE LR6 CR0 chunk ;;
{% endif %}
{% if k % 128 %}
    {{taps('tail', k % 128)}}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ;;
{% if n % 128 %}
    BEQ LR4 {{cr.groups}} store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR3 ;;
    BLT.S LR4 {{cr.groups}} group ;;
{% if n % 128 %}
    B next_row ;;
store_tail:
    ACTIVATE.QUANTIZE generic {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ;;
next_row:
{% endif %}
    SET LR10 LR1 ;; BLT.S LR10 {{cr.input_rows}} row ;;
    HALT ;;
