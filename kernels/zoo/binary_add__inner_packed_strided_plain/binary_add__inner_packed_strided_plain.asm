    SET LR0 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR14 125 ;;
    INC LR15 128 ;;
{% for ph in range(2) %}
{% for pw in range(2) %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    {% if ph %}INC LR12 {{ in0_d3 }} ;;{% endif %}
row_{{ph}}_{{pw}}:
    SET LR7 CR0 ; SET LR4 LR12 ;;
    {% if pw %}INC LR4 1 ;;{% endif %}
pixel_{{ph}}_{{pw}}:
{% for chunk in range((out0_d2 + 127) // 128) %}
    SET LR9 LR5 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% for j in range(chunk) %}
    ADD LR9 LR9 {{cr.chunk_offset}} ;;
{% endfor %}
    LD.MULT R0 LR9 {{cr.in0}} ;;
{% set count = [128, out0_d2 - chunk * 128] | min %}
{% if count > 1 %}
gather_{{ph}}_{{pw}}_{{chunk}}:
{% if chunk == (out0_d2 + 127) // 128 - 1 %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; INC LR10 1 ; ADD LR9 LR9 {{cr.stride}} ; LD.MULT R0 LR9 {{cr.in0}} ; BLT.S LR10 {{cr.last}} gather_{{ph}}_{{pw}}_{{chunk}} ;;
{% else %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; INC LR10 1 ; ADD LR9 LR9 {{cr.stride}} ; LD.MULT R0 LR9 {{cr.in0}} ; BLT.S LR10 LR14 gather_{{ph}}_{{pw}}_{{chunk}} ;;
{% endif %}
{% endif %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; INC LR10 1 ;;
    LD.MULT R0 LR8 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if chunk == (out0_d2 + 127) // 128 - 1 else 'CR15'}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
{% endfor %}
    INC LR4 2 ; INC LR7 1 ; BLT.S LR7 {{cr.width}} pixel_{{ph}}_{{pw}} ;;
    INC LR12 {{ 2 * in0_d3 }} ; INC LR6 1 ;;
    BLT.S LR12 LR15 nowrap_{{ph}}_{{pw}} ;;
    SUB LR12 LR12 LR15 ; INC LR5 1 ;;
nowrap_{{ph}}_{{pw}}:
    BLT.S LR6 {{cr.height}} row_{{ph}}_{{pw}} ;;
{% endfor %}
{% endfor %}
    HALT ;;
