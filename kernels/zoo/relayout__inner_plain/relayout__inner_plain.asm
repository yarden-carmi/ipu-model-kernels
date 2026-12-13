{# Each packed group concatenates four width vectors. #}
{% macro packed(n, tag) %}
{% for row in range((4 * in0_d3 + 127) // 128) %}
{% if not (n == 4 and in0_d3 % 128 == 0) %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% for c in range(n) %}
{% for part in range((in0_d3 + 127) // 128) %}
{% set a = [row * 128, c * in0_d3 + part * 128] | max %}
{% set b = [(row + 1) * 128, c * in0_d3 + (part + 1) * 128, (c + 1) * in0_d3] | min %}
{% if b > a %}
    SET LR1 LR3 ;;
{% for x in range(c) %} ADD LR1 LR1 {{cr.groupstride}} ;; {% endfor %}
    INC LR1 {{part}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if b - a == 128 and n == 4 and in0_d3 % 128 == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% else %}
{% if (b-a) // 8 %}
    SET LR6 {{cr.seed}} ; SET LR7 {{cr.seed}} ; SET LR8 {{cr.seed}} ;;
    SET LR9 {{cr.seed}} ; ADDBI LRD6 4 ;;
    ADDBI LRD8 4 ;;
    SET LR6 {{cr.seed}} ; SET LR8 {{cr.seed}} ; SET LR13 CR0 ;;
    ADDBI LRD6 {{a - c * in0_d3 - part * 128}} ; ADDBI LRD8 {{a - row * 128}} ; SET LR14 CR0 ;;
    INC LR14 {{(b-a)//8 - 2 if (b-a)//8 > 1 else 0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD6 LRD8 0 ;;
{% if (b-a)//8 > 1 %}
{{tag}}_reshape_{{row}}_{{c}}_{{part}}:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD6 LRD8 0 ; ADDBI LRD6 8 ; ADDBI LRD8 8 ; INC LR13 1 ; BLT.S LR13 LR14 {{tag}}_reshape_{{row}}_{{c}}_{{part}} ;;
{% endif %}
{% endif %}
{% if (b-a) % 8 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR6 {{a - c * in0_d3 - part * 128 + ((b-a)//8)*8}} ; INC LR7 {{a - row * 128 + ((b-a)//8)*8}} ; INC LR8 {{b - row * 128 - 2}} ;;
    DEC LR7 1 ; DEC LR6 1 ;;
{{tag}}_{{row}}_{{c}}_{{part}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR6 1 ; INC LR7 1 ; BLT.S LR7 LR8 {{tag}}_{{row}}_{{c}}_{{part}} ;;
{% endif %}
{% endif %}
{% endif %}
{% endfor %}
{% endfor %}
{% if not (n == 4 and in0_d3 % 128 == 0) %}
    ACTIVATE.QUANTIZE identity {% if row * 128 >= n * in0_d3 %}{{cr.one}}.H{% elif (row + 1) * 128 > n * in0_d3 %}{{cr.tails}}.{% if n == 4 %}L{% else %}H{% endif %}{% else %}{{cr.full}}.L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 LR11 ; SET LR4 CR0 ;;
height:
    SET LR3 LR12 ; SET LR5 CR0 ;;
{% if in0_d1 // 4 %}
group:
    {{ packed(4, 'full') }}
    ADD LR3 LR3 {{cr.channelend}} ; INC LR5 1 ; BLT.S LR5 {{cr.groups}} group ;;
{% endif %}
{% if in0_d1 % 4 %}
    {{ packed(in0_d1 % 4, 'tail') }}
{% endif %}
    INC LR12 {{(in0_d3 + 127)//128}} ; INC LR4 1 ; BLT.S LR4 {{cr.rows}} height ;;
    ADD LR11 LR11 {{cr.padrows}} ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
