# Spec Delta

## MODIFIED Requirements

### Requirement: Token login entry stays reachable

The login page SHALL keep a Token entry with lower visual weight than the primary form, and the entry SHALL open a token import form that offers a way back to phone-number login. The form SHALL accept one token or multiple lines in the supported batch format, and a successful import SHALL sign the user in with the imported account.

#### Scenario: Opening Token login from the primary form

- **WHEN** the user taps the Token entry at the bottom of the page
- **THEN** the page switches to the token input form and offers a way back to phone-number login

#### Scenario: Token login still works

- **WHEN** the user pastes a token the server accepts and submits the form
- **THEN** the user reaches the home page and can see that account's device list

#### Scenario: Import a batch

- **WHEN** the user pastes several valid token lines and submits the form
- **THEN** the accepted accounts are stored and the first accepted account becomes current
- **AND** the user reaches the home page with that account's data

#### Scenario: Token is rejected

- **WHEN** the pasted token is not accepted by the server
- **THEN** the system reports the failure and does not persist that token

#### Scenario: Partially valid batch

- **WHEN** a batch contains both accepted and rejected token lines
- **THEN** the accepted accounts are saved and the current session uses one of them
- **AND** the rejected lines are reported without discarding the accepted ones
